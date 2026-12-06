const History = require("./History")
const Identifier = require("./Identifier")
const Tree = require("./Tree")
const Types = require("./Types")

type Run = Types.Run<string, any, any>
type GoTo = Types.GoTo<string, any>
type State = Tree.BuiltState

-- The next cue of a run's timeline: its place in the state's `cues`, and when it runs.
type NextCue = { index: number, at: number }

const DEFAULT_MAX_MOVES = 16

-- The hooks of a machine made without any, shared so each machine does not make its own empty table.
-- Frozen tables read as read-only, so the cast lets it stand in for any machine's hooks.
const NO_HOOKS: Types.Hooks<any, any, any, any> = table.freeze({}) :: any

-- `warn` is missing outside Roblox.
const report: (string) -> () = (warn :: any) or print

--- One machine, made from a shared tree. It reads no clock and writes nothing: the owner passes the time.
const Machine = {}
Machine.__index = Machine

-- A `send` or `goTo` called while the machine moves, run once it has finished.
type Queued = {
	event: any?,
	target: string?,
	data: any,
	at: number,
	buffer: number?,
}

-- An event no state took, sent with a `buffer`, tried again until `expiresAt`.
type Buffered = { event: any, data: any, expiresAt: number }

type Fields = {
	identifier: Identifier.MachineIdentifier,
	tree: Tree.BuiltTree,
	context: any,
	hooks: Types.Hooks<any, any, any, any>,
	random: Random?,
	maxMoves: number,
	history: Types.History<any, any>?,
	-- The history entry of each recorded run, so leaving the state can set `leftAt`. Only made with a history.
	entryOf: { [Run]: Types.HistoryEntry<any, any> }?,
	path: { string },
	runs: { Run },
	time: number,
	isBusy: boolean,
	hasStopped: boolean,
	-- Made by the first call that has to wait.
	queue: { Queued }?,
	-- The earliest `endsAt` of the runs whose time is not up, so an idle `process` checks one number.
	nextEndsAt: number,
	-- Whether a state the machine is in has `onProcess`, which `process` must call every time.
	isPolling: boolean,
	-- Whether the machine moved, a handler ran or a time came up since `nextEndsAt` and `isPolling` were read. An `onProcess` that stays leaves them alone, because `process` keeps calling it until the machine moves.
	isStale: boolean,
	-- When each state that was left can be entered again, for states with a `cooldown`. Made by the first state left with one.
	cooldownEndOf: { [string]: number }?,
	-- The child each `remember` state was last in. Made by the first child left.
	rememberedOf: { [string]: string }?,
	-- When `pause` was called, `nil` while running.
	pausedAt: number?,
	-- How fast durations run, `nil` for 1.
	timeScale: number?,
	-- How many trace entries to keep, `nil` to keep none.
	traceLimit: number?,
	-- The last `traceLimit` events and time-ups, oldest first.
	trace: { TraceEntry }?,
	-- The group that processes this machine, told each time `nextEndsAt` or `isPolling` is read again.
	group: any?,
	-- The next cue of each run whose state has a timeline with cues left. Made by the first state entered with one.
	cueOf: { [Run]: NextCue }?,
	-- The events kept to try again, oldest first. Made by the first event kept.
	buffer: { Buffered }?,
}

type TraceEntry = Types.TraceEntry<any, string, any>

type Self = typeof(setmetatable({}::Fields, Machine))

-- Unknown targets already warned about, per tree, so a bad goTo warns once.
const warnedOf: { [any]: { [string]: boolean } } = setmetatable(
	{},
	{
		__mode = "k",
	}
) :: any

const function warnUnknown(self: Self, target: string)
	local warned = warnedOf[self.tree]

	if not warned then
		warned = {}
		warnedOf[self.tree] = warned
	end

	if not warned[target] then
		warned[target] = true
		report(`Canopy: '{target}' is not in the tree, so the machine stays where it is.`)
	end
end

-- Events outside the setup's `events` already warned about, per tree.
const warnedEventOf: { [any]: { [string]: boolean } } = setmetatable(
	{},
	{
		__mode = "k",
	}
) :: any

-- Warns once per tree about an event no state handled that the setup's `events` do not list, which is likely misspelt.
const function checkEvent(self: Self, event: any)
	const events = self.tree.events

	if not events or events[event] then
		return
	end

	local warned = warnedEventOf[self.tree]

	if not warned then
		warned = {}
		warnedEventOf[self.tree] = warned
	end

	if not warned[event] then
		warned[event] = true
		report(`Canopy: '{tostring(event)}' is not one of the events given to setup.`)
	end
end

-- Tags outside the setup's `tags` already warned about, per tree.
const warnedTagOf: { [any]: { [string]: boolean } } = setmetatable(
	{},
	{
		__mode = "k",
	}
) :: any

-- Warns once per tree about a tag the setup's `tags` do not list, which is likely misspelt.
const function checkTag(self: Self, tag: string)
	const tags = self.tree.tags

	if not tags or tags[tag] then
		return
	end

	local warned = warnedTagOf[self.tree]

	if not warned then
		warned = {}
		warnedTagOf[self.tree] = warned
	end

	if not warned[tag] then
		warned[tag] = true
		report(`Canopy: '{tostring(tag)}' is not one of the tags given to setup.`)
	end
end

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

-- Where a run's timer stands: frozen where the pause began (or where the run began, if later) while paused, else at `at`.
const function timerPoint(self: Self, run: Run, at: number): number
	const pausedAt = self.pausedAt

	if not pausedAt then
		return at
	end

	return math.max(pausedAt, run.startedAt)
end

-- Whether `run` is waiting on a finite duration that has not come up.

const function isTimed(run: Run): boolean
	const isFinite = run.endsAt < math.huge

	return isFinite and not run.isTimeUp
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
	} :: Fields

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

	return setmetatable(fields, Machine)
end

--- A started machine in the tree's `initial` state and its initial children.
function Machine.new(
	tree: Types.Tree<any, any, any, any, any>,
	context: any,
	options: Types.MachineOptions<any, any, any, any, any>?
): Types.Machine<any, any, any, any, any>
	const self = build("new", tree, context, options)

	self.isBusy = true
	transition(self, tree.initial, nil, self.time)
	self.isBusy = false
	settle(self)

	-- `Types.Machine` is the public face of these methods.
	return self :: any
end

--- Whether `value` was made by `new`.
function Machine.isMachine(value: unknown): boolean
	if type(value) ~= "table" then
		return false
	end

	return (value :: any).identifier == Identifier.machine
end

function Machine.process(self: Self, now: number): boolean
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

const function isValidBuffer(keepFor: any): boolean
	if type(keepFor) ~= "number" then
		return false
	end

	const isPositive = keepFor >= 0
	const isFinite = keepFor < math.huge

	return isPositive and isFinite
end

function Machine.send(self: Self, event: any, data: any?, at: number?, options: Types.SendOptions?): boolean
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

function Machine.goTo(self: Self, target: any, data: any?, at: number?): boolean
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

-- Whether a move to `target` with `data` at `at` is one a cooldown or `canEnter` refuses.
const function isTargetRefused(self: Self, target: string, data: any, at: number): boolean
	const targetPath = self.tree.pathOf[target]

	if not targetPath or not self.tree.hasEntryChecks then
		return false
	end

	return isRefused(self, target, targetPath, countShared(self, targetPath), data, at)
end

function Machine.isCoolingDown(self: Self, name: any, at: number?): boolean
	const cooldownEndOf = self.cooldownEndOf
	const endsAt = cooldownEndOf and cooldownEndOf[name]

	return endsAt ~= nil and (at or self.time) < endsAt
end

function Machine.getCooldownEnd(self: Self, name: any): number?
	const cooldownEndOf = self.cooldownEndOf

	return cooldownEndOf and cooldownEndOf[name]
end

function Machine.resetCooldown(self: Self, name: any?)
	const cooldownEndOf = self.cooldownEndOf

	if not cooldownEndOf then
		return
	end

	if name == nil then
		table.clear(cooldownEndOf)
	else
		cooldownEndOf[name] = nil
	end
end

function Machine.pause(self: Self, at: number?)
	if self.pausedAt or self.hasStopped then
		return
	end

	self.pausedAt = at or self.time
	refresh(self)
end

function Machine.resume(self: Self, at: number?)
	const pausedAt = self.pausedAt

	if not pausedAt then
		return
	end

	const time = at or self.time

	for _, run in self.runs do
		const point = timerPoint(self, run, time)
		const isWaiting = isTimed(run)
		const isAhead = run.endsAt > point

		if isWaiting and isAhead then
			run.endsAt += time - point
		end

		const nextCue = self.cueOf and self.cueOf[run]

		if nextCue and nextCue.at > point then
			nextCue.at += time - point
		end
	end

	self.pausedAt = nil
	self.time = math.max(self.time, time)
	refresh(self)
end

function Machine.isPaused(self: Self): boolean
	return self.pausedAt ~= nil
end

function Machine.setTimeScale(self: Self, scale: number, at: number?)
	if not isValidScale(scale) then
		error("Canopy: the time scale must be more than 0.", 2)
	end

	const previous = self.timeScale or 1
	const time = at or self.time

	for _, run in self.runs do
		const point = timerPoint(self, run, time)
		const isWaiting = isTimed(run)
		const isAhead = run.endsAt > point

		if isWaiting and isAhead then
			run.endsAt = point + (run.endsAt - point) * previous / scale
		end

		const nextCue = self.cueOf and self.cueOf[run]

		if nextCue and nextCue.at > point then
			nextCue.at = point + (nextCue.at - point) * previous / scale
		end
	end

	self.timeScale = if scale == 1 then nil else scale
	refresh(self)
end

function Machine.getTimeScale(self: Self): number
	return self.timeScale or 1
end

function Machine.hasTag(self: Self, tag: string): boolean
	const leaf = self.path[#self.path]

	if leaf and self.tree.tagsOf[leaf][tag] then
		return true
	end

	checkTag(self, tag)

	return false
end

function Machine.getTags(self: Self): { string }
	const leaf = self.path[#self.path]
	const tags = {}

	if not leaf then
		return tags
	end

	for tag in self.tree.tagsOf[leaf] do
		table.insert(tags, tag)
	end

	table.sort(tags)

	return tags
end

function Machine.getInfo(self: Self): any
	const leaf = self.path[#self.path]

	if not leaf then
		return nil
	end

	return self.tree.infoOf[leaf]
end

function Machine.forget(self: Self, name: any?)
	const rememberedOf = self.rememberedOf

	if not rememberedOf then
		return
	end

	if name == nil then
		table.clear(rememberedOf)
	else
		rememberedOf[name] = nil
	end
end

function Machine.stop(self: Self)
	if self.hasStopped then
		return
	end

	self.hasStopped = true
	self.isBusy = true

	const group = self.group

	if group then
		group:remove(self)
	end

	if self.queue then
		table.clear(self.queue)
	end

	self.buffer = nil

	while #self.path > 0 do
		exitLast(self, self.time)
	end
end

function Machine.isBuffered(self: Self, event: any): boolean
	for _, entry in self.buffer or {} do
		if entry.event == event then
			return true
		end
	end

	return false
end

function Machine.clearBuffer(self: Self, event: any?)
	const kept = self.buffer

	if not kept then
		return
	end

	if event == nil then
		table.clear(kept)
	else
		for index, entry in kept do
			if entry.event == event then
				table.remove(kept, index)

				break
			end
		end
	end

	refresh(self)
end

function Machine.isIn(self: Self, name: any): boolean
	return table.find(self.path, name) ~= nil
end

function Machine.canSend(self: Self, event: any, data: any?, at: number?): boolean
	if self.hasStopped then
		return false
	end

	for index = #self.path, 1, -1 do
		const handler = pickEvent(self.tree.stateOf[self.path[index]], event)
		const isTarget = type(handler) == "string"

		if isTarget and isTargetRefused(self, handler, data, at or self.time) then
			continue
		end

		if handler ~= nil then
			return true
		end
	end

	return false
end

-- A copy of a name-keyed table, or `nil` for a missing or empty one, so a snapshot holds no empty tables.
const function copyOrNil<Value>(source: { [string]: Value }?): { [string]: Value }?
	if source == nil or next(source) == nil then
		return nil
	end

	return table.clone(source)
end

function Machine.getSnapshot(self: Self): Types.Snapshot<any, any>
	const runs: { Types.SnapshotRun<any, any> } = table.create(#self.runs) :: any

	for index, run in self.runs do
		const nextCue = self.cueOf and self.cueOf[run]

		runs[index] = {
			name = run.name,
			data = run.data,
			startedAt = run.startedAt,
			endsAt = if run.endsAt < math.huge then run.endsAt else nil,
			isTimeUp = run.isTimeUp,
			cue = if nextCue then nextCue.index else nil,
			cueAt = if nextCue then nextCue.at else nil,
		}
	end

	return {
		runs = runs,
		time = self.time,
		pausedAt = self.pausedAt,
		timeScale = self.timeScale,
		cooldownEnds = copyOrNil(self.cooldownEndOf),
		remembered = copyOrNil(self.rememberedOf),
	}
end

-- Errors with `message` about a snapshot that cannot be restored, at the caller of `restore` (through `checkSnapshot`, `Machine.restore` and the builder).
const function refuseSnapshot(message: string): never
	error(`Canopy.restore: {message}`, 5)
end

-- Checks that `snapshot` describes a machine of `tree`, before anything is made from it.
const function checkSnapshot(tree: Tree.BuiltTree, snapshot: any)
	if type(snapshot) ~= "table" or type(snapshot.runs) ~= "table" then
		refuseSnapshot("the snapshot must be made by getSnapshot.")
	end

	const runs: { any } = snapshot.runs

	if #runs == 0 then
		refuseSnapshot("the snapshot has no states, which a stopped machine gives.")
	end

	if type(snapshot.time) ~= "number" then
		refuseSnapshot("the snapshot's 'time' must be a number.")
	end

	if snapshot.timeScale ~= nil and not isValidScale(snapshot.timeScale) then
		refuseSnapshot("the snapshot's 'timeScale' must be more than 0.")
	end

	for index, run in runs do
		if type(run) ~= "table" or type(run.name) ~= "string" then
			refuseSnapshot("each run of the snapshot needs a state's name.")
		end

		const isStartValid = type(run.startedAt) == "number"
		const isEndValid = run.endsAt == nil or type(run.endsAt) == "number"

		if not isStartValid or not isEndValid then
			refuseSnapshot(`the run of '{run.name}' needs a number 'startedAt' and 'endsAt'.`)
		end

		const path = tree.pathOf[run.name]
		const isAtDepth = path ~= nil and #path == index and path[index] == run.name
		const isUnderParent = index == 1 or (path ~= nil and path[index - 1] == runs[index - 1].name)

		if not isAtDepth or not isUnderParent then
			refuseSnapshot(`'{run.name}' is not where the snapshot puts it in the tree.`)
		end

		if run.cue ~= nil then
			const cues = tree.stateOf[run.name].cues
			const isIndex = type(run.cue) == "number" and cues ~= nil and cues[run.cue] ~= nil
			const isTime = type(run.cueAt) == "number"

			if not isIndex or not isTime then
				refuseSnapshot(`the run of '{run.name}' has a cue its state's timeline does not have.`)
			end
		end
	end

	const leaf = runs[#runs].name

	if tree.stateOf[leaf].initial then
		refuseSnapshot(`the snapshot ends at '{leaf}', which holds other states.`)
	end

	for name in snapshot.cooldownEnds or {} do
		if not tree.stateOf[name] then
			refuseSnapshot(`the snapshot has a cooldown for '{name}', which is not in the tree.`)
		end
	end

	for name, child in snapshot.remembered or {} do
		const childPath = tree.pathOf[child]
		const parentName = if childPath then childPath[#childPath - 1] else nil

		if parentName ~= name then
			refuseSnapshot(`the snapshot remembers '{child}' for '{name}', which the tree does not hold.`)
		end
	end
end

--- A machine put back where `snapshot` was taken, without running `onStart`, `record` or hooks. Each state's memory is made again.
function Machine.restore(
	tree: Types.Tree<any, any, any, any, any>,
	context: any,
	snapshot: Types.Snapshot<any, any>,
	options: Types.MachineOptions<any, any, any, any, any>?
): Types.Machine<any, any, any, any, any>
	const self = build("restore", tree, context, options)
	const given: any = snapshot

	checkSnapshot(self.tree, given)

	self.time = given.time
	self.pausedAt = given.pausedAt
	self.timeScale = if given.timeScale == 1 then nil else given.timeScale
	self.cooldownEndOf = if given.cooldownEnds then table.clone(given.cooldownEnds) else nil
	self.rememberedOf = if given.remembered then table.clone(given.remembered) else nil

	for _, saved in given.runs do
		const state: State = self.tree.stateOf[saved.name]
		const run: Run = {
			name = saved.name,
			data = saved.data,
			memory = if state.memory then state.memory(context, saved.data) else nil,
			startedAt = saved.startedAt,
			endsAt = saved.endsAt or math.huge,
			isTimeUp = saved.isTimeUp == true,
		}

		table.insert(self.path, saved.name)
		table.insert(self.runs, run)

		if saved.cue then
			const cueOf = self.cueOf or {}

			self.cueOf = cueOf
			cueOf[run] = {
				index = saved.cue,
				at = saved.cueAt,
			}
		end
	end

	refresh(self)

	-- `Types.Machine` is the public face of these methods.
	return self :: any
end

function Machine.isStopped(self: Self): boolean
	return self.hasStopped
end

function Machine.getPath(self: Self): { string }
	return table.clone(self.path)
end

function Machine.getLeaf(self: Self): string?
	return self.path[#self.path]
end

function Machine.getRun(self: Self, name: any): Run?
	const index = table.find(self.path, name)

	return if index then self.runs[index] else nil
end

function Machine.getTrace(self: Self, count: number?): { TraceEntry }
	const trace = self.trace

	if not trace then
		return {}
	end

	const first = if count then math.max(1, #trace - count + 1) else 1
	const entries = {}

	for index = first, #trace do
		table.insert(entries, table.clone(trace[index]))
	end

	return entries
end

function Machine.getContext(self: Self): any
	return self.context
end

function Machine.getHistory(self: Self): any
	return self.history
end

function Machine.getTree(self: Self): any
	return self.tree
end

return table.freeze(Machine)
