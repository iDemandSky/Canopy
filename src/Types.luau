--- The types of SuperState. `Context` is the machine's shared data, `Event` the names it can be sent, `Name` the names of its states, `Memory` a state's own data, and `Record` what a recorded state adds to the history.
const Identifier = require("./Identifier")

const typing = {}

--- One stay in a state, made on entry. `onStart` may change `endsAt`.
export type Run<Memory> = {
	name: string,
	--- The data of the `goTo` or event that entered the state.
	data: any,
	--- The state's own data, made on each entry by its `withMemory` factory, `nil` without one.
	memory: Memory,
	startedAt: number,
	--- When `onTimeUp` runs, `math.huge` for a state with no `duration`.
	endsAt: number,
	isTimeUp: boolean,
}

--- Where a state leads, made with `goTo`.
export type GoTo<Name> = {
	identifier: Identifier.GoToIdentifier,
	target: Name,
	data: any,
}

--- Seconds, or `{ min, max }` rolled on each entry.
export type Duration = number | { number }

--- A state's name, or a function returning a `GoTo` (`nil` lets the outer states handle it).
export type Handler<Context, Name, Memory> = Name | (context: Context, run: Run<Memory>, data: any) -> GoTo<Name>?

--- A state as given to `state`.
export type StateDefinition<Context, Event, Name, Memory, Record = nil> = {
	states: { [Name]: State<Context, Event, Name, Record> }?,
	--- The child it starts in; required when it has `states`.
	initial: Name?,
	--- Runs `onTimeUp` once the state has lasted this long.
	duration: Duration?,
	on: { [Event]: Handler<Context, Name, Memory> }?,
	--- Handles the end of `duration`; `nil` passes it to the outer states.
	onTimeUp: Handler<Context, Name, Memory>?,
	onStart: ((context: Context, run: Run<Memory>) -> ())?,
	--- Returns a `GoTo` to change state, or `nil` to stay.
	onProcess: ((context: Context, run: Run<Memory>, now: number) -> GoTo<Name>?)?,
	onEnd: ((context: Context, run: Run<Memory>) -> ())?,
	--- Records each entry in the machine's history, with what it returns.
	record: ((context: Context, run: Run<Memory>) -> Record)?,
}

--- A checked state, made with `state`. Its memory type is only known inside its own functions.
export type State<Context, Event, Name, Record = nil> = {
	identifier: Identifier.StateIdentifier,
	states: { [Name]: State<Context, Event, Name, Record> }?,
	initial: Name?,
	duration: Duration?,
	on: { [Event]: Handler<Context, Name, any> }?,
	onTimeUp: Handler<Context, Name, any>?,
	onStart: ((context: Context, run: Run<any>) -> ())?,
	onProcess: ((context: Context, run: Run<any>, now: number) -> GoTo<Name>?)?,
	onEnd: ((context: Context, run: Run<any>) -> ())?,
	record: ((context: Context, run: Run<any>) -> Record)?,
	memory: ((context: Context, data: any) -> any)?,
}

--- A tree as given to `tree`.
export type TreeDefinition<Context, Event, Name, Record = nil> = {
	initial: Name,
	states: { [Name]: State<Context, Event, Name, Record> },
}

--- A checked tree, shared by every machine made from it.
export type Tree<Context, Event, Name, Record = nil> = {
	identifier: Identifier.TreeIdentifier,
	initial: Name,
	--- Whether the tree has the state `name` at any depth.
	hasState: (self: Tree<Context, Event, Name, Record>, name: string) -> boolean,
	--- The names from the outermost state down to `name`.
	getPath: (self: Tree<Context, Event, Name, Record>, name: Name) -> { Name }?,
	--- The state that holds `name`, `nil` for an outermost state.
	getParent: (self: Tree<Context, Event, Name, Record>, name: Name) -> Name?,
	--- Whether `name` is `withinName` or a state inside it.
	isWithin: (self: Tree<Context, Event, Name, Record>, name: Name, withinName: Name) -> boolean,
}

--- One stay in a recorded state.
export type HistoryEntry<Name, Record> = {
	name: Name,
	--- What the state's `record` returned on entry.
	record: Record,
	--- The data of the `goTo` or event that entered the state.
	data: any,
	enteredAt: number,
	--- When the state was left, `nil` while the machine is still in it.
	leftAt: number?,
}

--- How a history is made.
export type HistoryOptions = {
	--- How many entries it keeps, dropping the oldest. 16 by default.
	limit: number?,
}

--- The entries of recorded states, oldest first, made with `history`.
export type History<Name, Record> = {
	identifier: Identifier.HistoryIdentifier,
	--- The last `count` entries (all by default), oldest first.
	getEntries: (self: History<Name, Record>, count: number?) -> { HistoryEntry<Name, Record> },
	--- The records of the last `count` entries (all by default), oldest first.
	getRecords: (self: History<Name, Record>, count: number?) -> { Record },
	--- The newest entry.
	getLast: (self: History<Name, Record>) -> HistoryEntry<Name, Record>?,
	--- Whether the newest records equal `records`, in order.
	endsWith: (self: History<Name, Record>, records: { Record }) -> boolean,
	--- Removes every entry.
	clear: (self: History<Name, Record>) -> (),
}

--- What the owner is told as the machine enters, leaves and moves.
export type Hooks<Context, Name> = {
	onEnter: ((context: Context, name: Name, run: Run<any>) -> ())?,
	onExit: ((context: Context, name: Name, run: Run<any>) -> ())?,
	onChanged: ((context: Context, path: { Name }, previousPath: { Name }, at: number) -> ())?,
}

--- How a machine is made.
export type MachineOptions<Context, Name, Record = nil> = {
	--- The start time, 0 by default.
	at: number?,
	hooks: Hooks<Context, Name>?,
	--- Rolls `{ min, max }` durations, `math.random` by default.
	random: Random?,
	--- How many moves one `process` may make, so states that send each other back and forth cannot hang. 16 by default.
	maxMoves: number?,
	--- Where the entries of recorded states go, made by `history`.
	history: History<Name, Record>?,
}

--- One machine, made from a tree with `new`.
export type Machine<Context, Event, Name, Record = nil> = {
	identifier: Identifier.MachineIdentifier,
	--- Runs time-ups and `onProcess` until nothing changes. Returns whether the machine moved.
	process: (self: Machine<Context, Event, Name, Record>, now: number) -> boolean,
	--- Sends an event to the innermost state, then outwards until one handles it. Returns whether the machine moved.
	send: (self: Machine<Context, Event, Name, Record>, event: Event, data: any?, at: number?) -> boolean,
	--- Moves to `target` at once. Returns `false` for a state the tree does not have.
	goTo: (self: Machine<Context, Event, Name, Record>, target: Name, data: any?, at: number?) -> boolean,
	--- Leaves every state, innermost first, and stops the machine for good.
	stop: (self: Machine<Context, Event, Name, Record>) -> (),
	--- Whether the machine is in `name`, or in a state inside it.
	isIn: (self: Machine<Context, Event, Name, Record>, name: Name) -> boolean,
	isStopped: (self: Machine<Context, Event, Name, Record>) -> boolean,
	--- A copy of the names it is in, outermost first.
	getPath: (self: Machine<Context, Event, Name, Record>) -> { Name },
	--- The innermost state it is in.
	getLeaf: (self: Machine<Context, Event, Name, Record>) -> Name?,
	--- The run of `name` while the machine is in it.
	getRun: (self: Machine<Context, Event, Name, Record>, name: Name) -> Run<any>?,
	getContext: (self: Machine<Context, Event, Name, Record>) -> Context,
	getTree: (self: Machine<Context, Event, Name, Record>) -> Tree<Context, Event, Name, Record>,
	--- The history given in its options.
	getHistory: (self: Machine<Context, Event, Name, Record>) -> History<Name, Record>?,
}

--- A state builder whose memory type is set, made by `withMemory`.
export type MemoryBuilder<Context, Event, Name, Memory, Record = nil> = {
	state: (self: MemoryBuilder<Context, Event, Name, Memory, Record>, definition: StateDefinition<Context, Event, Name, Memory, Record>) -> State<Context, Event, Name, Record>,
}

--- The builders of one machine's types, made by `setup`.
export type Setup<Context, Event, Name, Record = nil> = {
	--- A checked state with no memory.
	state: (definition: StateDefinition<Context, Event, Name, nil, Record>) -> State<Context, Event, Name, Record>,
	--- Gives the next state its own memory, made by `factory` on each entry and typed from what it returns.
	withMemory: <Memory>(factory: (context: Context, data: any) -> Memory) -> MemoryBuilder<Context, Event, Name, Memory, Record>,
	--- A checked tree. Errors on a repeated name, a missing `initial` or a handler leading to an unknown state.
	tree: (definition: TreeDefinition<Context, Event, Name, Record>) -> Tree<Context, Event, Name, Record>,
	--- Where a state leads, returned from `onProcess` or a handler. `data` reaches every state entered.
	goTo: (target: Name, data: any?) -> GoTo<Name>,
	--- A started machine in the tree's `initial` state and its initial children.
	new: (
		tree: Tree<Context, Event, Name, Record>,
		context: Context,
		options: MachineOptions<Context, Name, Record>?
	) -> Machine<Context, Event, Name, Record>,
	--- A history to give to `new`, keeping the last `limit` entries (16 by default).
	history: (options: HistoryOptions?) -> History<Name, Record>,
}

return table.freeze(typing)
