const History = require("./History")
const Identifier = require("./Identifier")
const Tree = require("./Tree")
const Types = require("./Types")

type Run = Types.Run<string, any, any>
type GoTo = Types.GoTo<string, any>
type State = Tree.BuiltState

const DEFAULT_MAX_MOVES = 16

-- The hooks of a machine made without any, shared so each machine does not make its own empty table.
-- Frozen tables read as read-only, so the cast lets it stand in for any machine's hooks.
const NO_HOOKS: Types.Hooks<any, any, any> = table.freeze({}) :: any

-- `warn` is missing outside Roblox.
const report: (string) -> () = (warn :: any) or print

--- One machine, made from a shared tree. It reads no clock and writes nothing: the owner passes the time.
const Machine = {}
Machine.__index = Machine

-- A `send` or `goTo` called while the machine moves, run once it has finished.
type Queued = { event: any?, target: string?, data: any, at: number }

type Fields = {
	identifier: Identifier.MachineIdentifier,
	tree: Tree.BuiltTree,
	context: any,
	hooks: Types.Hooks<any, any, any>,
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
}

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
		report(`SuperState: '{target}' is not in the tree, so the machine stays where it is.`)
	end
end

const function enter(self: Self, name: string, data: any, at: number)
	const state: State = self.tree.stateOf[name]
	const run: Run = {
		name = name,
		data = data,
		memory = if state.memory then state.memory(self.context, data) else nil,
		startedAt = at,
		endsAt = if state.duration ~= nil then at + Tree.rollDuration(state.duration, self.random) else math.huge,
		isTimeUp = false,
	}

	table.insert(self.path, name)
	table.insert(self.runs, run)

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

	if state.onEnd then
		state.onEnd(self.context, run)
	end

	if self.hooks.onExit then
		self.hooks.onExit(self.context, name, run)
	end
end

-- Leaves the states below the shared part of both paths (a target already in the path is left and entered again), then enters down to the target and its initial states.
const function transition(self: Self, target: string, data: any, at: number): boolean
	const targetPath: { string }? = self.tree.pathOf[target]

	if not targetPath then
		warnUnknown(self, target)

		return false
	end

	self.isStale = true

	const onChanged = self.hooks.onChanged
	const previousPath = if onChanged then table.clone(self.path) else nil
	local shared = 0

	while shared < #targetPath and self.path[shared + 1] == targetPath[shared + 1] do
		shared += 1
	end

	if shared == #targetPath then
		shared -= 1
	end

	while #self.path > shared do
		exitLast(self, at)
	end

	for index = shared + 1, #targetPath do
		enter(self, targetPath[index], data, at)
	end

	local state: State = self.tree.stateOf[target]

	while state.initial do
		enter(self, state.initial, data, at)
		state = self.tree.stateOf[state.initial]
	end

	if onChanged then
		onChanged(self.context, table.clone(self.path), previousPath :: { string }, at)
	end

	return true
end

-- Runs one handler. Returns whether it moved the machine, and whether it handled the event (a function returning `nil` passes it on).
const function handle(self: Self, handler: any, run: Run, data: any, at: number): (boolean, boolean)
	self.isStale = true

	if type(handler) == "string" then
		return transition(self, handler, data, at), true
	end

	const call: (any, Run, any) -> any = handler
	const goTo = call(self.context, run, data)

	if goTo == nil then
		return false, false
	end

	if not Tree.isGoTo(goTo) then
		report(`SuperState: a handler of '{run.name}' returned something that is not a goTo.`)

		return false, false
	end

	return transition(self, (goTo :: GoTo).target, (goTo :: GoTo).data, at), true
end

-- Gives a handler from the state at `depth` outwards; the first state that handles it decides. `pick` reads the handler of a state for `key`, so no function is made per call.
const function dispatch(
	self: Self,
	pick: (state: State, key: any) -> any,
	key: any,
	data: any,
	at: number,
	depth: number
): boolean
	for index = depth, 1, -1 do
		const state: State = self.tree.stateOf[self.path[index]]
		const handler = pick(state, key)

		if handler ~= nil then
			const hasMoved, isHandled = handle(self, handler, self.runs[index], data, at)

			if isHandled then
				return hasMoved
			end
		end
	end

	return false
end

const function pickEvent(state: State, event: any): any
	const on = state.on

	return on and on[event]
end

const function pickTimeUp(state: State, _: any): any
	return state.onTimeUp
end

const function sendEvent(self: Self, event: any, data: any, at: number): boolean
	return dispatch(self, pickEvent, event, data, at, #self.path)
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
			sendEvent(self, queued.event, queued.data, queued.at)
		else
			transition(self, queued.target :: string, queued.data, queued.at)
		end

		self.isBusy = false
	end
end

-- One step of `process`: the first time up, then the first `onProcess` that returns a `goTo`, outermost first.
const function step(self: Self, now: number): boolean
	for index, run in self.runs do
		const hasEnded = not run.isTimeUp and now >= run.endsAt

		if hasEnded then
			run.isTimeUp = true
			self.isStale = true

			if dispatch(self, pickTimeUp, nil, nil, run.endsAt, index) then
				return true
			end
		end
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

		if not Tree.isGoTo(goTo) then
			report(`SuperState: '{run.name}' returned something that is not a goTo from onProcess.`)

			continue
		end

		if transition(self, goTo.target, goTo.data, now) then
			return true
		end
	end

	return false
end

-- Reads again what an idle `process` checks. Called once user code has run, because `onStart` and handlers may change `endsAt`.
const function refresh(self: Self)
	local nextEndsAt = math.huge
	local isPolling = false

	for _, run in self.runs do
		const isWaiting = not run.isTimeUp and run.endsAt < nextEndsAt

		if isWaiting then
			nextEndsAt = run.endsAt
		end

		if self.tree.stateOf[run.name].onProcess then
			isPolling = true
		end
	end

	self.nextEndsAt = nextEndsAt
	self.isPolling = isPolling
	self.isStale = false
end

-- Runs the calls that waited, then reads again what an idle `process` checks if it may have changed.
const function settle(self: Self)
	flush(self)

	if self.isStale then
		refresh(self)
	end
end

--- A started machine in the tree's `initial` state and its initial children.
function Machine.new(
	tree: Types.Tree<any, any, any, any, any>,
	context: any,
	options: Types.MachineOptions<any, any, any, any>?
): Types.Machine<any, any, any, any, any>
	if not Tree.isTree(tree) then
		error("SuperState.new: the tree must be made with tree.", 3)
	end

	const given: Types.MachineOptions<any, any, any, any> = options or {}
	const maxMoves = given.maxMoves or DEFAULT_MAX_MOVES

	if type(maxMoves) ~= "number" or maxMoves < 1 then
		error("SuperState.new: 'maxMoves' must be 1 or more.", 3)
	end

	if given.history ~= nil and not History.isHistory(given.history) then
		error("SuperState.new: 'history' must be made with history.", 3)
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

	const self: Self = setmetatable(fields, Machine)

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
			report(`SuperState: stopped after {moves} moves in one process, at '{table.concat(self.path, " > ")}'.`)

			break
		end
	end

	if self.isStale then
		refresh(self)
	end

	return moves > 0
end

function Machine.send(self: Self, event: any, data: any?, at: number?): boolean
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
			}
		)

		return false
	end

	self.isBusy = true

	const hasMoved = sendEvent(self, event, data, time)

	self.isBusy = false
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
	settle(self)

	return hasMoved
end

function Machine.stop(self: Self)
	if self.hasStopped then
		return
	end

	self.hasStopped = true
	self.isBusy = true

	if self.queue then
		table.clear(self.queue)
	end

	while #self.path > 0 do
		exitLast(self, self.time)
	end
end

function Machine.isIn(self: Self, name: any): boolean
	return table.find(self.path, name) ~= nil
end

function Machine.canSend(self: Self, event: any): boolean
	if self.hasStopped then
		return false
	end

	for index = #self.path, 1, -1 do
		const handler = pickEvent(self.tree.stateOf[self.path[index]], event)

		if handler ~= nil then
			return true
		end
	end

	return false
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
