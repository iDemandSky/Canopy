--- The types of SuperState. `Context` is the machine's shared data, `Event` the names it can be sent, `Name` the names of its states, and `Memory` a state's own data.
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
export type StateDefinition<Context, Event, Name, Memory> = {
	states: { [Name]: State<Context, Event, Name> }?,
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
}

--- A checked state, made with `state`. Its memory type is only known inside its own functions.
export type State<Context, Event, Name> = {
	identifier: Identifier.StateIdentifier,
	states: { [Name]: State<Context, Event, Name> }?,
	initial: Name?,
	duration: Duration?,
	on: { [Event]: Handler<Context, Name, any> }?,
	onTimeUp: Handler<Context, Name, any>?,
	onStart: ((context: Context, run: Run<any>) -> ())?,
	onProcess: ((context: Context, run: Run<any>, now: number) -> GoTo<Name>?)?,
	onEnd: ((context: Context, run: Run<any>) -> ())?,
	memory: ((context: Context, data: any) -> any)?,
}

--- A tree as given to `tree`.
export type TreeDefinition<Context, Event, Name> = {
	initial: Name,
	states: { [Name]: State<Context, Event, Name> },
}

--- A checked tree, shared by every machine made from it.
export type Tree<Context, Event, Name> = {
	identifier: Identifier.TreeIdentifier,
	initial: Name,
	--- Whether the tree has the state `name` at any depth.
	hasState: (self: Tree<Context, Event, Name>, name: string) -> boolean,
	--- The names from the outermost state down to `name`.
	getPath: (self: Tree<Context, Event, Name>, name: Name) -> { Name }?,
	--- The state that holds `name`, `nil` for an outermost state.
	getParent: (self: Tree<Context, Event, Name>, name: Name) -> Name?,
	--- Whether `name` is `withinName` or a state inside it.
	isWithin: (self: Tree<Context, Event, Name>, name: Name, withinName: Name) -> boolean,
}

--- What the owner is told as the machine enters, leaves and moves.
export type Hooks<Context, Name> = {
	onEnter: ((context: Context, name: Name, run: Run<any>) -> ())?,
	onExit: ((context: Context, name: Name, run: Run<any>) -> ())?,
	onChanged: ((context: Context, path: { Name }, previousPath: { Name }, at: number) -> ())?,
}

--- How a machine is made.
export type MachineOptions<Context, Name> = {
	--- The start time, 0 by default.
	at: number?,
	hooks: Hooks<Context, Name>?,
	--- Rolls `{ min, max }` durations, `math.random` by default.
	random: Random?,
	--- How many moves one `process` may make, so states that send each other back and forth cannot hang. 16 by default.
	maxMoves: number?,
}

--- One machine, made from a tree with `new`.
export type Machine<Context, Event, Name> = {
	identifier: Identifier.MachineIdentifier,
	--- Runs time-ups and `onProcess` until nothing changes. Returns whether the machine moved.
	process: (self: Machine<Context, Event, Name>, now: number) -> boolean,
	--- Sends an event to the innermost state, then outwards until one handles it. Returns whether the machine moved.
	send: (self: Machine<Context, Event, Name>, event: Event, data: any?, at: number?) -> boolean,
	--- Moves to `target` at once. Returns `false` for a state the tree does not have.
	goTo: (self: Machine<Context, Event, Name>, target: Name, data: any?, at: number?) -> boolean,
	--- Leaves every state, innermost first, and stops the machine for good.
	stop: (self: Machine<Context, Event, Name>) -> (),
	--- Whether the machine is in `name`, or in a state inside it.
	isIn: (self: Machine<Context, Event, Name>, name: Name) -> boolean,
	isStopped: (self: Machine<Context, Event, Name>) -> boolean,
	--- A copy of the names it is in, outermost first.
	getPath: (self: Machine<Context, Event, Name>) -> { Name },
	--- The innermost state it is in.
	getLeaf: (self: Machine<Context, Event, Name>) -> Name?,
	--- The run of `name` while the machine is in it.
	getRun: (self: Machine<Context, Event, Name>, name: Name) -> Run<any>?,
	getContext: (self: Machine<Context, Event, Name>) -> Context,
	getTree: (self: Machine<Context, Event, Name>) -> Tree<Context, Event, Name>,
}

--- A state builder whose memory type is set, made by `withMemory`.
export type MemoryBuilder<Context, Event, Name, Memory> = {
	state: (self: MemoryBuilder<Context, Event, Name, Memory>, definition: StateDefinition<Context, Event, Name, Memory>) -> State<Context, Event, Name>,
}

--- The builders of one machine's types, made by `setup`.
export type Setup<Context, Event, Name> = {
	--- A checked state with no memory.
	state: (definition: StateDefinition<Context, Event, Name, nil>) -> State<Context, Event, Name>,
	--- Gives the next state its own memory, made by `factory` on each entry and typed from what it returns.
	withMemory: <Memory>(factory: (context: Context, data: any) -> Memory) -> MemoryBuilder<Context, Event, Name, Memory>,
	--- A checked tree. Errors on a repeated name, a missing `initial` or a handler leading to an unknown state.
	tree: (definition: TreeDefinition<Context, Event, Name>) -> Tree<Context, Event, Name>,
	--- Where a state leads, returned from `onProcess` or a handler. `data` reaches every state entered.
	goTo: (target: Name, data: any?) -> GoTo<Name>,
	--- A started machine in the tree's `initial` state and its initial children.
	new: (
		tree: Tree<Context, Event, Name>,
		context: Context,
		options: MachineOptions<Context, Name>?
	) -> Machine<Context, Event, Name>,
}

return table.freeze(typing)
