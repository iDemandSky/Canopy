-- What a machine runs on every move: `process`, `send` and `goTo`, and what they call, from entering and leaving states to timers, cues, the trace and the kept events. Kept in one module so these calls stay local.
const Fields = require("./Fields")
const History = require("../History")
const Identifier = require("../Identifier")
const Tree = require("../Tree")
const Types = require("../Types")
const Warnings = require("./Warnings")

type Self = Fields.Self
type Run = Fields.Run
type GoTo = Fields.GoTo
type State = Fields.State
type TraceEntry = Fields.TraceEntry
type Queued = Fields.Queued

const report = Warnings.report
const warnUnknown = Warnings.warnUnknown
const checkEvent = Warnings.checkEvent

const DEFAULT_MAX_MOVES = 16

-- The hooks of a machine made without any, shared so each machine does not make its own empty table.
-- Frozen tables read as read-only, so the cast lets it stand in for any machine's hooks.
const NO_HOOKS: Types.Hooks<any, any, any, any> = table.freeze({}) :: any

--- The methods of every machine, filled in by `Machine/init`. One flat table, so a method costs one lookup.
const Methods: { [string]: any } = {}
Methods.__index = Methods

const function enter(self: Self, name: string, data: any, at: number)
	const state: State = self.tree.stateOf[name]

	if state.cooldown and self.cooldownEndOf then
		self.cooldownEndOf[name] = nil
	end

	const run: Run = {
		name = name,
		data = data,
		memory = if state.memory then state.memory(self.context, data) else nil,
		startedAt = at,
		endsAt = if state.duration ~= nil then at
				+ Tree.rollDuration(state.duration, self.random) / (self.timeScale or 1)
			else math.huge,
		isTimeUp = false,
	}

	table.insert(self.path, name)
	table.insert(self.runs, run)

	const tagOf = self.tagOf

	if tagOf then
		const tag = tagOf[name]

		if tag and not self.isDeleting then
			self.world:add(self.entity, tag)
		end
	end

	const cues = state.cues

	if cues then
		const cueOf = self.cueOf or {}

		self.cueOf = cueOf
		cueOf[run] = {
			index = 1,
			at = at + cues[1].at / (self.timeScale or 1),
		}
	end

	if state.record and self.history then
		const entry: Types.HistoryEntry<any, any> = {
			name = name,
			record = state.record(self.context, run),
			enteredAt = at,
			leftAt = nil,
		}

		const entryOf = self.entryOf :: { [Run]: Types.HistoryEntry<any, any> }

		entryOf[run] = entry
		History.push(self.history :: any, entry)
	end

	if state.onStart then
		state.onStart(self.context, run)
	end

	if self.hooks.onEnter then
		self.hooks.onEnter(self.context, name, run)
	end
end

const function exitLast(self: Self, at: number)
	const name = table.remove(self.path) :: string
	const run = table.remove(self.runs) :: Run
	const state: State = self.tree.stateOf[name]
	const entryOf = self.entryOf
	const entry = entryOf and entryOf[run]
	const tagOf = self.tagOf

	if tagOf then
		const tag = tagOf[name]

		if tag and not self.isDeleting then
			self.world:remove(self.entity, tag)
		end
	end

	if entryOf and entry then
		entry.leftAt = at
		entryOf[run] = nil
	end

	if state.cues and self.cueOf then
		self.cueOf[run] = nil
	end

	if state.cooldown then
		const cooldownEndOf = self.cooldownEndOf or {}

		self.cooldownEndOf = cooldownEndOf
		cooldownEndOf[name] = at + state.cooldown
	end

	if self.tree.hasRemember then
		const parentName = self.path[#self.path]

		if parentName and self.tree.stateOf[parentName].remember then
			const rememberedOf = self.rememberedOf or {}

			self.rememberedOf = rememberedOf
			rememberedOf[parentName] = name
		end
	end

	if state.onEnd then
		state.onEnd(self.context, run)
	end

	if self.hooks.onExit then
		self.hooks.onExit(self.context, name, run)
	end
end

-- How many states at the top of the path a move to `targetPath` keeps. A target already in the path is left and entered again, so it is never kept.
const function countShared(self: Self, targetPath: { string }): number
	local shared = 0

	while shared < #targetPath and self.path[shared + 1] == targetPath[shared + 1] do
		shared += 1
	end

	if shared == #targetPath then
		shared -= 1
	end

	return shared
end

-- The child entered below `name`: the one it remembers, else its `initial`. A child the machine is in now is about to be left and remembered, so it counts as remembered already.
const function childToEnter(self: Self, name: string): string?
	const state: State = self.tree.stateOf[name]

	if not state.initial then
		return nil
	end

	if not state.remember then
		return state.initial
	end

	const index = table.find(self.path, name)
	const current = if index then self.path[index + 1] else nil

	if current then
		return current
	end

	const rememberedOf = self.rememberedOf

	return rememberedOf and rememberedOf[name] or state.initial
end

-- Whether `name` cannot be entered at `at` because of its cooldown. A state the machine is in would be left and entered again, which its cooldown refuses.
const function isCoolingDown(self: Self, cooldown: number, name: string, at: number): boolean
	if table.find(self.path, name) then
		return cooldown > 0
	end

	const cooldownEndOf = self.cooldownEndOf
	const endsAt = cooldownEndOf and cooldownEndOf[name]

	return endsAt ~= nil and at < endsAt
end

-- Whether `name` cannot be entered with `data` at `at`: it is cooling down, or its `canEnter` says no.
const function isBlocked(self: Self, name: string, data: any, at: number): boolean
	const state: State = self.tree.stateOf[name]
	const cooldown = state.cooldown

	if cooldown and isCoolingDown(self, cooldown, name, at) then
		return true
	end

	const canEnter = state.canEnter

	return canEnter ~= nil and not canEnter(self.context, data)
end

-- Whether a move to `target` would enter a state that is blocked. Only called for a tree with entry checks.
const function isRefused(self: Self, target: string, targetPath: { string }, shared: number, data: any, at: number): boolean
	for index = shared + 1, #targetPath do
		if isBlocked(self, targetPath[index], data, at) then
			return true
		end
	end

	local child = childToEnter(self, target)

	while child do
		if isBlocked(self, child, data, at) then
			return true
		end

		child = childToEnter(self, child)
	end

	return false
end

-- Leaves the states below the shared part of both paths, then enters down to the target and its initial or remembered children. Returns whether it moved, and whether a cooldown or `canEnter` refused the move.
const function transition(self: Self, target: string, data: any, at: number): (boolean, boolean)
	const targetPath: { string }? = self.tree.pathOf[target]

	if not targetPath then
		warnUnknown(self, target)

		return false, false
	end

	const shared = countShared(self, targetPath)

	if self.tree.hasEntryChecks and isRefused(self, target, targetPath, shared, data, at) then
		return false, true
	end

	self.isStale = true

	-- Annotated, because one solver loses the hook's type through the recursive state functions.
	const onChanged: ((any, { string }, { string }, number) -> ())? = self.hooks.onChanged
	const previousPath = if onChanged then table.clone(self.path) else nil

	while #self.path > shared do
		exitLast(self, at)
	end

	for index = shared + 1, #targetPath do
		enter(self, targetPath[index], data, at)
	end

	local child = childToEnter(self, target)

	while child do
		enter(self, child, data, at)
		child = childToEnter(self, child)
	end

	if onChanged then
		onChanged(self.context, table.clone(self.path), previousPath :: { string }, at)
	end

	return true, false
end

-- Runs one handler. Returns whether it moved the machine, and whether it handled the event (a function returning `nil`, or a move a cooldown or `canEnter` refuses, passes it on).
const function handle(self: Self, handler: any, run: Run, data: any, at: number): (boolean, boolean)
	self.isStale = true

	if type(handler) == "string" then
		const hasMoved, isRefusedMove = transition(self, handler, data, at)

		return hasMoved, not isRefusedMove
	end

	const call: (any, Run, any) -> any = handler
	const goTo = call(self.context, run, data)

	if goTo == nil then
		return false, false
	end

	if Tree.isStay(goTo) then
		return false, true
	end

	if not Tree.isGoTo(goTo) then
		report(`Canopy: a handler of '{run.name}' returned something that is not a goTo or stay.`)

		return false, false
	end

	const hasMoved, isRefusedMove = transition(self, (goTo :: GoTo).target, (goTo :: GoTo).data, at)

	return hasMoved, not isRefusedMove
end

-- Gives a handler from the state at `depth` outwards; the first state that handles it decides. `pick` reads the handler of a state for `key`, so no function is made per call. Returns whether the machine moved, and the state that handled it.
const function dispatch(
	self: Self,
	pick: (state: State, key: any) -> any,
	key: any,
	data: any,
	at: number,
	depth: number
): (boolean, string?)
	for index = depth, 1, -1 do
		const name = self.path[index]
		const handler = pick(self.tree.stateOf[name], key)

		if handler ~= nil then
			const hasMoved, isHandled = handle(self, handler, self.runs[index], data, at)

			if isHandled then
				return hasMoved, name
			end
		end
	end

	return false, nil
end

-- Whether events and time-ups are traced, by a kept trace or an `onEvent` hook.
const function isTracing(self: Self): boolean
	const isKept = self.traceLimit ~= nil
	const isHooked = self.hooks.onEvent ~= nil

	return isKept or isHooked
end

-- Keeps `entry` in the trace and tells the `onEvent` hook.
const function note(self: Self, entry: TraceEntry)
	const trace = self.trace
	const limit = self.traceLimit

	if trace and limit then
		table.insert(trace, entry)

		if #trace > limit then
			table.remove(trace, 1)
		end
	end

	const onEvent = self.hooks.onEvent

	if onEvent then
		onEvent(self.context, table.clone(entry))
	end
end

-- Keeps `event` to try again until `expiresAt`. An earlier copy of it takes the new data and expiry, and keeps its place.
const function keep(self: Self, event: any, data: any, expiresAt: number)
	const kept = self.buffer or {}

	self.buffer = kept

	for _, entry in kept do
		if entry.event == event then
			entry.data = data
			entry.expiresAt = expiresAt

			return
		end
	end

	table.insert(
		kept,
		{
			event = event,
			data = data,
			expiresAt = expiresAt,
		}
	)
	self.isStale = true
end

const function pickEvent(state: State, event: any): any
	const on = state.on

	return on and on[event]
end

const function pickTimeUp(state: State, _: any): any
	return state.onTimeUp
end

const function sendEvent(self: Self, event: any, data: any, at: number, keepFor: number?): boolean
	const hasMoved, handledBy = dispatch(self, pickEvent, event, data, at, #self.path)

	if handledBy == nil and keepFor and keepFor > 0 then
		keep(self, event, data, at + keepFor)
	end

	if handledBy == nil then
		checkEvent(self, event)
	end

	const isKept = self.traceLimit ~= nil
	const isHooked = self.hooks.onEvent ~= nil

	if isKept or isHooked then
		note(
			self,
			{
				event = event,
				isTimeUp = false,
				data = data,
				at = at,
				handledBy = handledBy,
				hasMoved = hasMoved,
			}
		)
	end

	return hasMoved
end

const function flush(self: Self)
	const queue = self.queue

	if not queue then
		return
	end

	while #queue > 0 and not self.hasStopped do
		const queued = table.remove(queue, 1) :: Queued

		self.isBusy = true

		if queued.event ~= nil then
			sendEvent(self, queued.event, queued.data, queued.at, queued.buffer)
		else
			transition(self, queued.target :: string, queued.data, queued.at)
		end

		self.isBusy = false
	end
end
-- Runs the cues due by `limit`, each state's in order of time, outermost state first. A `send` or `goTo` from a cue waits until `step` returns, as from any state function, so every cue due runs first.
const function runCues(self: Self, limit: number)
	const cueOf = self.cueOf

	if not cueOf or next(cueOf) == nil then
		return
	end

	for _, run in self.runs do
		const nextCue = cueOf[run]

		if not nextCue then
			continue
		end

		const cues = self.tree.stateOf[run.name].cues :: { Tree.Cue }

		while nextCue.at <= limit and cueOf[run] == nextCue do
			const cue = cues[nextCue.index]
			const following = cues[nextCue.index + 1]

			self.isStale = true

			if following then
				nextCue.index += 1
				nextCue.at += (following.at - cue.at) / (self.timeScale or 1)
			else
				cueOf[run] = nil
			end

			cue.run(self.context, run)
		end
	end
end

-- The earliest `endsAt` of the runs whose time is not up, `math.huge` for none.
const function firstEnd(self: Self): number
	local first = math.huge

	for _, run in self.runs do
		const isWaiting = not run.isTimeUp and run.endsAt < first

		if isWaiting then
			first = run.endsAt
		end
	end

	return first
end

-- One step of `process`: the cues due, the first time up, then the first `onProcess` that returns a `goTo`, outermost first.
const function step(self: Self, now: number): boolean
	if self.cueOf then
		runCues(self, math.min(now, firstEnd(self)))
	end

	for index, run in self.runs do
		const hasEnded = not run.isTimeUp and now >= run.endsAt

		if hasEnded then
			run.isTimeUp = true
			self.isStale = true

			const hasMoved, handledBy = dispatch(self, pickTimeUp, nil, nil, run.endsAt, index)

			if isTracing(self) then
				note(
					self,
					{
						event = nil,
						isTimeUp = true,
						data = nil,
						at = run.endsAt,
						handledBy = handledBy,
						hasMoved = hasMoved,
					}
				)
			end

			if hasMoved then
				return true
			end
		end
	end

	if self.cueOf then
		runCues(self, now)
	end

	for _, run in self.runs do
		const state: State = self.tree.stateOf[run.name]

		if not state.onProcess then
			continue
		end

		const goTo = state.onProcess(self.context, run, now)

		if goTo == nil then
			continue
		end

		if Tree.isStay(goTo) then
			continue
		end

		if not Tree.isGoTo(goTo) then
			report(`Canopy: '{run.name}' returned something that is not a goTo or stay from onProcess.`)

			continue
		end

		if transition(self, goTo.target, goTo.data, now) then
			return true
		end
	end

	return false
end

-- Reads again what an idle `process` checks, and tells the machine's group. Called once user code has run, because `onStart` and handlers may change `endsAt`. A paused machine waits for nothing.
const function refresh(self: Self)
	local nextEndsAt = math.huge
	local isPolling = false

	if not self.pausedAt then
		for _, run in self.runs do
			const isWaiting = not run.isTimeUp and run.endsAt < nextEndsAt

			if isWaiting then
				nextEndsAt = run.endsAt
			end

			if self.tree.stateOf[run.name].onProcess then
				isPolling = true
			end
		end

		const cueOf = self.cueOf

		if cueOf then
			for _, nextCue in cueOf do
				if nextCue.at < nextEndsAt then
					nextEndsAt = nextCue.at
				end
			end
		end
	end

	const kept = self.buffer

	if kept and #kept > 0 then
		isPolling = true
	end

	-- An actor with messages waiting is processed on the next step, paused or not.
	const mailbox = self.mailbox

	if mailbox and #mailbox > 0 then
		isPolling = true
	end

	self.nextEndsAt = nextEndsAt
	self.isPolling = isPolling
	self.isStale = false

	const group = self.group

	if group then
		group:schedule(self)
	end
end

-- Runs the calls that waited, then reads again what an idle `process` checks if it may have changed.
const function settle(self: Self)
	flush(self)

	if self.isStale then
		refresh(self)
	end
end

const function isValidScale(scale: any): boolean
	if type(scale) ~= "number" then
		return false
	end

	const isPositive = scale > 0
	const isFinite = scale < math.huge

	return isPositive and isFinite
end
-- A machine in no state yet, with its options checked. `source` names the builder in errors.
const function build(
	source: string,
	tree: Types.Tree<any, any, any, any, any>,
	context: any,
	options: Types.MachineOptions<any, any, any, any, any>?
): Self
	if not Tree.isTree(tree) then
		error(`Canopy.{source}: the tree must be made with tree.`, 4)
	end

	const given: Types.MachineOptions<any, any, any, any, any> = options or {}
	const maxMoves = given.maxMoves or DEFAULT_MAX_MOVES

	if type(maxMoves) ~= "number" or maxMoves < 1 then
		error(`Canopy.{source}: 'maxMoves' must be 1 or more.`, 4)
	end

	if given.history ~= nil and not History.isHistory(given.history) then
		error(`Canopy.{source}: 'history' must be made with history.`, 4)
	end

	-- Only the fields every machine has are in the constructor, because Luau sizes the table for every key listed there, `nil` ones included, and 17 keys would double it. The optional ones are set below when given.
	const fields = {
		identifier = Identifier.machine,
		tree = tree :: any,
		context = context,
		hooks = given.hooks or NO_HOOKS,
		maxMoves = maxMoves,
		path = {},
		runs = {},
		time = given.at or 0,
		isBusy = false,
		hasStopped = false,
		nextEndsAt = math.huge,
		isPolling = false,
		isStale = true,
	} :: Fields.Fields

	if given.random then
		fields.random = given.random
	end

	if given.history then
		fields.history = given.history
		fields.entryOf = {}
	end

	if given.timeScale ~= nil and given.timeScale ~= 1 then
		if not isValidScale(given.timeScale) then
			error(`Canopy.{source}: 'timeScale' must be more than 0.`, 4)
		end

		fields.timeScale = given.timeScale
	end

	if given.trace ~= nil then
		const isCount = type(given.trace) == "number"

		if not isCount or given.trace < 1 then
			error(`Canopy.{source}: 'trace' must be 1 or more.`, 4)
		end

		fields.traceLimit = given.trace
		fields.trace = {}
	end

	return setmetatable(fields, Methods)
end

-- Tries the kept events again at `at`, oldest first, dropping those that expired. One that a state takes leaves the buffer, and is traced then; one that is passed on again is not traced.
const function retryBuffer(self: Self, at: number)
	const kept = self.buffer

	if not kept or #kept == 0 then
		return
	end

	local index = 1

	while index <= #kept and not self.hasStopped do
		const entry = kept[index]

		if at > entry.expiresAt then
			table.remove(kept, index)
			self.isStale = true

			continue
		end

		self.isBusy = true

		const hasMoved, handledBy = dispatch(self, pickEvent, entry.event, entry.data, at, #self.path)

		self.isBusy = false

		if handledBy == nil then
			index = (table.find(kept, entry) or index - 1) + 1

			continue
		end

		const position = table.find(kept, entry)

		if position then
			table.remove(kept, position)
		end

		self.isStale = true

		if isTracing(self) then
			note(
				self,
				{
					event = entry.event,
					isTimeUp = false,
					data = entry.data,
					at = at,
					handledBy = handledBy,
					hasMoved = hasMoved,
				}
			)
		end

		flush(self)
		index = 1
	end
end

const function isValidBuffer(keepFor: any): boolean
	if type(keepFor) ~= "number" then
		return false
	end

	const isPositive = keepFor >= 0
	const isFinite = keepFor < math.huge

	return isPositive and isFinite
end

function Methods.process(self: Self, now: number): boolean
	if self.isBusy or self.hasStopped then
		return false
	end

	self.time = now

	if self.pausedAt then
		return false
	end

	const isIdle = not self.isPolling and now < self.nextEndsAt

	if isIdle then
		return false
	end

	local moves = 0

	while true do
		self.isBusy = true

		const hasMoved = step(self, now)

		self.isBusy = false
		flush(self)

		if not hasMoved then
			break
		end

		moves += 1

		if self.hasStopped then
			break
		end

		if moves >= self.maxMoves then
			report(`Canopy: stopped after {moves} moves in one process, at '{table.concat(self.path, " > ")}'.`)

			break
		end
	end

	if self.buffer then
		retryBuffer(self, now)
	end

	if self.isStale then
		refresh(self)
	end

	return moves > 0
end

function Methods.send(self: Self, event: any, data: any?, at: number?, options: Types.SendOptions?): boolean
	const keepFor = if options then options.buffer else nil

	if keepFor ~= nil and not isValidBuffer(keepFor) then
		error("Canopy: 'buffer' must be seconds, 0 or more.", 2)
	end

	if self.hasStopped then
		return false
	end

	const time = at or self.time

	if self.isBusy then
		const queue = self.queue or {}

		self.queue = queue
		table.insert(
			queue,
			{
				event = event,
				data = data,
				at = time,
				buffer = keepFor,
			}
		)

		return false
	end

	self.isBusy = true

	const hasMoved = sendEvent(self, event, data, time, keepFor)

	self.isBusy = false
	flush(self)

	if hasMoved and self.buffer then
		retryBuffer(self, time)
	end

	settle(self)

	return hasMoved
end

function Methods.goTo(self: Self, target: any, data: any?, at: number?): boolean
	if self.hasStopped then
		return false
	end

	const time = at or self.time

	if self.isBusy then
		const queue = self.queue or {}

		self.queue = queue
		table.insert(
			queue,
			{
				target = target,
				data = data,
				at = time,
			}
		)

		return self.tree.pathOf[target] ~= nil
	end

	self.isBusy = true

	const hasMoved = transition(self, target, data, time)

	self.isBusy = false
	flush(self)

	if hasMoved and self.buffer then
		retryBuffer(self, time)
	end

	settle(self)

	return hasMoved
end

return table.freeze({
	Methods = Methods,
	enter = enter,
	exitLast = exitLast,
	countShared = countShared,
	isRefused = isRefused,
	transition = transition,
	dispatch = dispatch,
	isTracing = isTracing,
	note = note,
	pickEvent = pickEvent,
	sendEvent = sendEvent,
	flush = flush,
	step = step,
	refresh = refresh,
	settle = settle,
	isValidScale = isValidScale,
	isValidBuffer = isValidBuffer,
	build = build,
})
