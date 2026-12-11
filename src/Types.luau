--- The public types of Canopy. `Context` is the machine's shared data, `Event` the names it can be sent, `Name` the names of its states, `Data` what events and goTos carry, `Memory` a state's own data, and `Record` what a recorded state adds to the history.
const Identifier = require("./Identifier")

const typing = {}

--- One stay in a state, as its own functions see it. `onStart` may change `endsAt`.
export type Run<Name, Data, Memory> = {
	name: Name,
	--- The data of the `goTo` or event that entered the state.
	data: Data?,
	--- The state's own data, made on each entry by its `withMemory` factory, `nil` without one.
	memory: Memory,
	startedAt: number,
	--- When `onTimeUp` runs, `math.huge` for a state with no `duration`.
	endsAt: number,
	isTimeUp: boolean,
}

--- One stay in a state, as code outside the state sees it. A state's memory is its own, so it is left out.
export type RunInfo<Name, Data> = {
	name: Name,
	data: Data?,
	startedAt: number,
	endsAt: number,
	isTimeUp: boolean,
}

--- Where a state leads, made with `goTo`.
export type GoTo<Name, Data> = {
	identifier: Identifier.GoToIdentifier,
	target: Name,
	data: Data?,
}

--- Seconds, or `{ min, max }` rolled on each entry.
export type Duration = number | { number }

--- What a handler, `onTimeUp` function or `onProcess` returns, made with `stay`: the event is handled, and the machine stays where it is.
export type Stay = { identifier: Identifier.StayIdentifier }

--- A state's name, or a function returning a `GoTo` to move, `Stay` to take the event without moving, or `nil` to let the outer states handle it.
export type Handler<Context, Name, Data, Memory> =
	| Name
	| (context: Context, run: Run<Name, Data, Memory>, data: Data?) -> (GoTo<Name, Data> | Stay)?

--- A state as given to `state`.
export type StateDefinition<Context, Event, Name, Data, Memory, Record, Info = nil> = {
	states: { [Name]: State<Context, Event, Name, Data, Record> }?,
	--- The child it starts in; required when it has `states`.
	initial: Name?,
	--- Runs `onTimeUp` once the state has lasted this long.
	duration: Duration?,
	on: { [Event]: Handler<Context, Name, Data, Memory> }?,
	--- Handles the end of `duration`; `nil` passes it to the outer states.
	onTimeUp: Handler<Context, Name, Data, Memory>?,
	onStart: ((context: Context, run: Run<Name, Data, Memory>) -> ())?,
	--- Returns a `GoTo` to change state, or `nil` (or `Stay`) to stay.
	onProcess: ((context: Context, run: Run<Name, Data, Memory>, now: number) -> (GoTo<Name, Data> | Stay)?)?,
	onEnd: ((context: Context, run: Run<Name, Data, Memory>) -> ())?,
	--- Records each entry in the machine's history, with what it returns.
	record: ((context: Context, run: Run<Name, Data, Memory>) -> Record)?,
	--- Enters the child it was last in, rather than `initial`, until `forget` clears it. Only for a state with `states`.
	remember: boolean?,
	--- Seconds after leaving before it can be entered again. A refused move passes the event to the outer states.
	cooldown: number?,
	--- Whether the state may be entered, given what the move carries. A refused move passes the event to the outer states, as a cooldown does.
	canEnter: ((context: Context, data: Data?) -> boolean)?,
	--- Functions run at set seconds into the state, such as `[0.2] = spawnHitbox`. Each runs once per entry, in order of time, if the machine is still in the state; one at the end of `duration` runs before `onTimeUp`. Only for side effects: to move, send an event or call `goTo`.
	timeline: { [number]: (context: Context, run: Run<Name, Data, Memory>) -> () }?,
	--- Names this state, and every state inside it, answers `true` to in `hasTag`, such as `"canMove"`.
	tags: { string }?,
	--- Fixed data about the state, such as an animation or a walk speed, shared by every machine. A state without it takes the `info` of the nearest state holding it.
	info: Info?,
}

--- A checked state, made with `state`. Only Canopy reads its fields.
export type State<Context, Event, Name, Data, Record = nil> = { identifier: Identifier.StateIdentifier }

--- A tree as given to `tree`.
export type TreeDefinition<Context, Event, Name, Data, Record = nil> = {
	initial: Name,
	states: { [Name]: State<Context, Event, Name, Data, Record> },
}

--- A checked tree, shared by every machine made from it.
export type Tree<Context, Event, Name, Data, Record = nil, Info = nil> = {
	identifier: Identifier.TreeIdentifier,
	initial: Name,
	--- Whether the tree has the state `name` at any depth.
	hasState: (self: Tree<Context, Event, Name, Data, Record, Info>, name: string) -> boolean,
	--- The names from the outermost state down to `name`.
	getPath: (self: Tree<Context, Event, Name, Data, Record, Info>, name: Name) -> { Name }?,
	--- The state that holds `name`, `nil` for an outermost state.
	getParent: (self: Tree<Context, Event, Name, Data, Record, Info>, name: Name) -> Name?,
	--- Whether `name` is `withinName` or a state inside it.
	isWithin: (self: Tree<Context, Event, Name, Data, Record, Info>, name: Name, withinName: Name) -> boolean,
	--- The `info` of `name`, or of the nearest state holding it that has one.
	getInfo: (self: Tree<Context, Event, Name, Data, Record, Info>, name: Name) -> Info?,
	--- `snapshot` packed into a buffer, for sending over the network. Read it back with `decodeSnapshot` on the same tree. Each run's data must be nil, a boolean, a number or a string.
	encodeSnapshot: (self: Tree<Context, Event, Name, Data, Record, Info>, snapshot: Snapshot<Name, Data>) -> buffer,
	--- The snapshot packed in `data` by `encodeSnapshot` on the same tree, to give to `restore`.
	decodeSnapshot: (self: Tree<Context, Event, Name, Data, Record, Info>, data: buffer) -> Snapshot<Name, Data>,
}

--- One stay in a recorded state.
export type HistoryEntry<Name, Record> = {
	name: Name,
	--- What the state's `record` returned on entry.
	record: Record,
	enteredAt: number,
	--- When the state was left, `nil` while the machine is still in it.
	leftAt: number?,
}

--- How a history is made.
export type HistoryOptions<Name = string, Record = nil> = {
	--- How many entries it keeps, dropping the oldest. 16 by default.
	limit: number?,
	--- Entries to start with, oldest first, such as those `getEntries` returned before a restore. Each is copied.
	entries: { HistoryEntry<Name, Record> }?,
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
	--- The time from entering the oldest of the last `count` entries (all by default) to leaving the newest, or to `now` while the machine is still in it. Without `now`, an entry not yet left ends where it started.
	getDuration: (self: History<Name, Record>, count: number?, now: number?) -> number,
	--- Removes every entry.
	clear: (self: History<Name, Record>) -> (),
}

--- One run in a snapshot. `endsAt` is `nil` for a state with no duration, so the snapshot holds no `math.huge`.
export type SnapshotRun<Name, Data> = {
	name: Name,
	data: Data?,
	startedAt: number,
	endsAt: number?,
	isTimeUp: boolean,
	--- Which cue of the state's timeline runs next, counting from 1, and when. `nil` once every cue has run, or for a state without a timeline.
	cue: number?,
	cueAt: number?,
}

--- Where a machine stands, as plain data to send to clients or save, made by `getSnapshot` and read by `restore`. State memory is left out and made again on restore.
export type Snapshot<Name, Data> = {
	--- The runs of the states the machine is in, outermost first.
	runs: { SnapshotRun<Name, Data> },
	--- The last process time.
	time: number,
	pausedAt: number?,
	--- `nil` for 1.
	timeScale: number?,
	--- When each state that was left with a cooldown can be entered again.
	cooldownEnds: { [Name]: number }?,
	--- The child each `remember` state was last in.
	remembered: { [Name]: Name }?,
}

--- One event or time-up the machine was given, kept by `trace` and told to `onEvent`.
export type TraceEntry<Event, Name, Data> = {
	--- The event, `nil` for a time-up.
	event: Event?,
	isTimeUp: boolean,
	data: Data?,
	--- The time of the event, or the end of the duration for a time-up.
	at: number,
	--- The state whose handler took it, `nil` when no state did.
	handledBy: Name?,
	hasMoved: boolean,
}

--- What the owner is told as the machine enters, leaves and moves.
export type Hooks<Context, Event, Name, Data> = {
	onEnter: ((context: Context, name: Name, run: RunInfo<Name, Data>) -> ())?,
	onExit: ((context: Context, name: Name, run: RunInfo<Name, Data>) -> ())?,
	onChanged: ((context: Context, path: { Name }, previousPath: { Name }, at: number) -> ())?,
	--- After each event and time-up, with what happened to it.
	onEvent: ((context: Context, entry: TraceEntry<Event, Name, Data>) -> ())?,
}

--- How a machine is made.
--- How `send` treats an event no state takes.
export type SendOptions = {
	--- Seconds to keep the event and try it again, after each move and on each `process`, until a state takes it. Sending the same event again replaces the kept one.
	buffer: number?,
}

export type MachineOptions<Context, Event, Name, Data, Record = nil> = {
	--- The start time, 0 by default.
	at: number?,
	hooks: Hooks<Context, Event, Name, Data>?,
	--- Rolls `{ min, max }` durations, `math.random` by default.
	random: Random?,
	--- How many moves one `process` may make, so states that send each other back and forth cannot hang. 16 by default.
	maxMoves: number?,
	--- Where the entries of recorded states go, made by `history`.
	history: History<Name, Record>?,
	--- How many events and time-ups to keep for `getTrace`. None by default.
	trace: number?,
	--- How fast durations run: 2 halves them, 0.5 doubles them. 1 by default.
	timeScale: number?,
}

--- One machine, made from a tree with `new`.
export type Machine<Context, Event, Name, Data, Record = nil, Info = nil> = {
	identifier: Identifier.MachineIdentifier,
	--- Runs time-ups and `onProcess` until nothing changes. Returns whether the machine moved.
	process: (self: Machine<Context, Event, Name, Data, Record, Info>, now: number) -> boolean,
	--- Sends an event to the innermost state, then outwards until one handles it. Returns whether the machine moved.
	send: (
		self: Machine<Context, Event, Name, Data, Record, Info>,
		event: Event,
		data: Data?,
		at: number?,
		options: SendOptions?
	) -> boolean,
	--- Whether `event` is kept in the buffer, to be tried again.
	isBuffered: (self: Machine<Context, Event, Name, Data, Record, Info>, event: Event) -> boolean,
	--- Drops `event` from the buffer, or every kept event.
	clearBuffer: (self: Machine<Context, Event, Name, Data, Record, Info>, event: Event?) -> (),
	--- Moves to `target` at once. Returns `false` for a state the tree does not have.
	goTo: (self: Machine<Context, Event, Name, Data, Record, Info>, target: Name, data: Data?, at: number?) -> boolean,
	--- Freezes every duration and skips `process` until `resume`. Events and goTos still work.
	pause: (self: Machine<Context, Event, Name, Data, Record, Info>, at: number?) -> (),
	--- Unfreezes the durations, pushing each end back by the time it was paused.
	resume: (self: Machine<Context, Event, Name, Data, Record, Info>, at: number?) -> (),
	isPaused: (self: Machine<Context, Event, Name, Data, Record, Info>) -> boolean,
	--- Changes how fast durations run from `at` on, stretching or shrinking the time each state has left. More than 0.
	setTimeScale: (self: Machine<Context, Event, Name, Data, Record, Info>, scale: number, at: number?) -> (),
	getTimeScale: (self: Machine<Context, Event, Name, Data, Record, Info>) -> number,
	--- Leaves every state, innermost first, and stops the machine for good.

	stop: (self: Machine<Context, Event, Name, Data, Record, Info>) -> (),
	--- Whether the machine is in `name`, or in a state inside it.
	isIn: (self: Machine<Context, Event, Name, Data, Record, Info>, name: Name) -> boolean,
	--- Whether a state the machine is in has a handler for `event`, without sending it. A handler function counts even though it may pass the event on; a move that a cooldown at `at`, or a `canEnter` given `data`, would refuse does not.
	canSend: (self: Machine<Context, Event, Name, Data, Record, Info>, event: Event, data: Data?, at: number?) -> boolean,
	--- Whether `name` was left less than its `cooldown` ago, at `at` (the last process time by default).
	isCoolingDown: (self: Machine<Context, Event, Name, Data, Record, Info>, name: Name, at: number?) -> boolean,
	--- When `name` could be entered again after it was last left, even if that time has passed. `nil` when it has no cooldown, was never left, is being run or was reset.

	getCooldownEnd: (self: Machine<Context, Event, Name, Data, Record, Info>, name: Name) -> number?,
	--- Ends the cooldown of `name`, or of every state.
	resetCooldown: (self: Machine<Context, Event, Name, Data, Record, Info>, name: Name?) -> (),
	--- Clears the child `name` remembers, or what every state remembers, so it enters `initial` again.
	forget: (self: Machine<Context, Event, Name, Data, Record, Info>, name: Name?) -> (),
	--- Whether a state on the active path has `tag`.
	hasTag: (self: Machine<Context, Event, Name, Data, Record, Info>, tag: string) -> boolean,
	--- The tags of every state on the active path, sorted, in a new list.
	getTags: (self: Machine<Context, Event, Name, Data, Record, Info>) -> { string },
	--- The `info` of the innermost state it is in, or of the nearest state holding it that has one.
	getInfo: (self: Machine<Context, Event, Name, Data, Record, Info>) -> Info?,


	isStopped: (self: Machine<Context, Event, Name, Data, Record, Info>) -> boolean,
	--- A copy of the names it is in, outermost first.
	getPath: (self: Machine<Context, Event, Name, Data, Record, Info>) -> { Name },
	--- The innermost state it is in.
	getLeaf: (self: Machine<Context, Event, Name, Data, Record, Info>) -> Name?,
	--- The run of `name` while the machine is in it, without its memory.
	getRun: (self: Machine<Context, Event, Name, Data, Record, Info>, name: Name) -> RunInfo<Name, Data>?,
	getContext: (self: Machine<Context, Event, Name, Data, Record, Info>) -> Context,
	getTree: (self: Machine<Context, Event, Name, Data, Record, Info>) -> Tree<Context, Event, Name, Data, Record, Info>,
	--- The history given in its options.
	getHistory: (self: Machine<Context, Event, Name, Data, Record, Info>) -> History<Name, Record>?,
	--- The last `count` events and time-ups (all kept by default), oldest first. Empty unless `trace` was given in the options.
	getTrace: (self: Machine<Context, Event, Name, Data, Record, Info>, count: number?) -> { TraceEntry<Event, Name, Data> },
	--- Where the machine stands, as plain data for `restore`.

	getSnapshot: (self: Machine<Context, Event, Name, Data, Record, Info>) -> Snapshot<Name, Data>,
	--- The machine as readable text, for `print` or a `TextLabel`: where it is, how long each timed state has left at `now` (its last process time by default), and its tags, pause, time scale, cooldowns, buffered events and latest trace.
	describe: (self: Machine<Context, Event, Name, Data, Record, Info>, now: number?) -> string,
	--- Calls `listener` as each state is entered, after the `onEnter` hook. Returns a function that disconnects it.
	onEnter: (
		self: Machine<Context, Event, Name, Data, Record, Info>,
		listener: (context: Context, name: Name, run: RunInfo<Name, Data>) -> ()
	) -> () -> (),
	--- Calls `listener` as each state is left, after the `onExit` hook. Returns a function that disconnects it.
	onExit: (
		self: Machine<Context, Event, Name, Data, Record, Info>,
		listener: (context: Context, name: Name, run: RunInfo<Name, Data>) -> ()
	) -> () -> (),
	--- Calls `listener` after each move, after the `onChanged` hook. Returns a function that disconnects it.
	onChanged: (
		self: Machine<Context, Event, Name, Data, Record, Info>,
		listener: (context: Context, path: { Name }, previousPath: { Name }, at: number) -> ()
	) -> () -> (),
	--- Calls `listener` after each event and time-up, after the `onEvent` hook. Returns a function that disconnects it.
	onEvent: (
		self: Machine<Context, Event, Name, Data, Record, Info>,
		listener: (context: Context, entry: TraceEntry<Event, Name, Data>) -> ()
	) -> () -> (),
}

--- Machines processed together, made with `group`. A machine that only waits on a duration costs nothing until it ends.
export type Group<Context, Event, Name, Data, Record = nil, Info = nil> = {
	identifier: Identifier.GroupIdentifier,
	--- Adds a machine. A machine is in one group at most; a stopped machine is not added.
	add: (self: Group<Context, Event, Name, Data, Record, Info>, machine: Machine<Context, Event, Name, Data, Record, Info>) -> (),
	remove: (self: Group<Context, Event, Name, Data, Record, Info>, machine: Machine<Context, Event, Name, Data, Record, Info>) -> (),
	has: (self: Group<Context, Event, Name, Data, Record, Info>, machine: Machine<Context, Event, Name, Data, Record, Info>) -> boolean,
	--- Processes the machines that poll with `onProcess` and those whose next duration has ended. Returns how many moved.
	process: (self: Group<Context, Event, Name, Data, Record, Info>, now: number) -> number,
	getSize: (self: Group<Context, Event, Name, Data, Record, Info>) -> number,
	--- The machines in the group, in no order.
	getMachines: (self: Group<Context, Event, Name, Data, Record, Info>) -> { Machine<Context, Event, Name, Data, Record, Info> },
	--- The machines in the state `name`, or in a state inside it, in no order, in a new list. Indexed from the first call for `name`, so asking again costs only the machines found.
	getMachinesIn: (self: Group<Context, Event, Name, Data, Record, Info>, name: Name) -> { Machine<Context, Event, Name, Data, Record, Info> },
	--- How many machines are in the state `name`, or in a state inside it.
	countIn: (self: Group<Context, Event, Name, Data, Record, Info>, name: Name) -> number,
	--- The machines with a state on the active path that has `tag`, in no order, in a new list. Checks every machine.
	getMachinesWithTag: (self: Group<Context, Event, Name, Data, Record, Info>, tag: string) -> { Machine<Context, Event, Name, Data, Record, Info> },
	--- How many machines have a state on the active path with `tag`. Checks every machine.
	countWithTag: (self: Group<Context, Event, Name, Data, Record, Info>, tag: string) -> number,
	--- Pauses every machine in the group, and each one added while paused, at `at` (each machine's last process time by default). A machine its owner paused stays paused when the group resumes.
	pause: (self: Group<Context, Event, Name, Data, Record, Info>, at: number?) -> (),
	--- Resumes the machines the group paused, unless their owner paused them too.
	resume: (self: Group<Context, Event, Name, Data, Record, Info>, at: number?) -> (),
	isPaused: (self: Group<Context, Event, Name, Data, Record, Info>) -> boolean,
	--- Multiplies the time scale of every machine in the group, and of each one added later, by `scale` from `at` on. More than 0.
	setTimeScale: (self: Group<Context, Event, Name, Data, Record, Info>, scale: number, at: number?) -> (),
	getTimeScale: (self: Group<Context, Event, Name, Data, Record, Info>) -> number,
}

--- Machines that run side by side on one context, one per region, made by `parallel`.
export type Parallel<Context, Event, Name, Data, Record = nil, Info = nil> = {
	identifier: Identifier.ParallelIdentifier,
	--- Processes every region. Returns whether any moved.
	process: (self: Parallel<Context, Event, Name, Data, Record, Info>, now: number) -> boolean,
	--- Sends the event to every region. Returns whether any moved.
	send: (
		self: Parallel<Context, Event, Name, Data, Record, Info>,
		event: Event,
		data: Data?,
		at: number?,
		options: SendOptions?
	) -> boolean,
	--- Moves the region that holds `target`.
	goTo: (self: Parallel<Context, Event, Name, Data, Record, Info>, target: Name, data: Data?, at: number?) -> boolean,
	--- Whether any region has a handler for `event`, as `Machine.canSend` reads it.
	canSend: (self: Parallel<Context, Event, Name, Data, Record, Info>, event: Event, data: Data?, at: number?) -> boolean,
	isIn: (self: Parallel<Context, Event, Name, Data, Record, Info>, name: Name) -> boolean,
	--- Whether a state on the active path of any region has `tag`.
	hasTag: (self: Parallel<Context, Event, Name, Data, Record, Info>, tag: string) -> boolean,
	getTags: (self: Parallel<Context, Event, Name, Data, Record, Info>) -> { string },
	pause: (self: Parallel<Context, Event, Name, Data, Record, Info>, at: number?) -> (),
	resume: (self: Parallel<Context, Event, Name, Data, Record, Info>, at: number?) -> (),
	setTimeScale: (self: Parallel<Context, Event, Name, Data, Record, Info>, scale: number, at: number?) -> (),
	stop: (self: Parallel<Context, Event, Name, Data, Record, Info>) -> (),
	--- Whether every region has stopped.
	isStopped: (self: Parallel<Context, Event, Name, Data, Record, Info>) -> boolean,
	--- The machine of the region named `regionName`, `nil` for a name it does not have.
	getRegion: (self: Parallel<Context, Event, Name, Data, Record, Info>, regionName: string) -> Machine<Context, Event, Name, Data, Record, Info>?,
	--- The names of the regions, sorted, in a new list.
	getRegionNames: (self: Parallel<Context, Event, Name, Data, Record, Info>) -> { string },
	--- A snapshot of each region, by its name.
	getSnapshot: (self: Parallel<Context, Event, Name, Data, Record, Info>) -> { [string]: Snapshot<Name, Data> },
	getContext: (self: Parallel<Context, Event, Name, Data, Record, Info>) -> Context,
	--- Each region under its name, described as `Machine.describe` describes a machine.
	describe: (self: Parallel<Context, Event, Name, Data, Record, Info>, now: number?) -> string,
	--- Listens to `onEnter` on every region. Returns a function that disconnects it from all of them.
	onEnter: (
		self: Parallel<Context, Event, Name, Data, Record, Info>,
		listener: (context: Context, name: Name, run: RunInfo<Name, Data>) -> ()
	) -> () -> (),
	--- Listens to `onExit` on every region. Returns a function that disconnects it from all of them.
	onExit: (
		self: Parallel<Context, Event, Name, Data, Record, Info>,
		listener: (context: Context, name: Name, run: RunInfo<Name, Data>) -> ()
	) -> () -> (),
	--- Listens to `onChanged` on every region, each with that region's path. Returns a function that disconnects it from all of them.
	onChanged: (
		self: Parallel<Context, Event, Name, Data, Record, Info>,
		listener: (context: Context, path: { Name }, previousPath: { Name }, at: number) -> ()
	) -> () -> (),
	--- Listens to `onEvent` on every region. Returns a function that disconnects it from all of them.
	onEvent: (
		self: Parallel<Context, Event, Name, Data, Record, Info>,
		listener: (context: Context, entry: TraceEntry<Event, Name, Data>) -> ()
	) -> () -> (),
}

--- A state builder whose memory type is set, made by `withMemory`.
export type MemoryBuilder<Context, Event, Name, Data, Memory, Record = nil, Info = nil> = {
	state: (self: MemoryBuilder<Context, Event, Name, Data, Memory, Record, Info>, definition: StateDefinition<Context, Event, Name, Data, Memory, Record, Info>) -> State<Context, Event, Name, Data, Record>,
}

--- How `setup` is called.
export type SetupOptions<Event> = {
	--- Every event of the machine. Each `on` key is checked against it when the state is built, and `send` warns once about an event outside it, because the type checker does not check the keys of an `on` table.
	events: { Event },
	--- Every tag a state may have. Each state's `tags` are checked against it when the state is built, and `hasTag` warns once about a tag outside it.
	tags: { string }?,
}

--- The builders of one kind of machine, made by `setup`.

export type Setup<Context, Event, Name, Data, Record = nil, Info = nil> = {
	--- A checked state with no memory.
	state: (
		definition: StateDefinition<Context, Event, Name, Data, nil, Record, Info>
	) -> State<Context, Event, Name, Data, Record>,
	--- Gives the next state its own memory, made by `factory` on each entry and typed from what it returns.
	withMemory: <Memory>(
		factory: (context: Context, data: Data?) -> Memory
	) -> MemoryBuilder<Context, Event, Name, Data, Memory, Record, Info>,
	--- A checked tree. Errors on a repeated name, a missing `initial` or a handler leading to an unknown state.
	tree: (
		definition: TreeDefinition<Context, Event, Name, Data, Record>
	) -> Tree<Context, Event, Name, Data, Record, Info>,
	--- Where a state leads, returned from `onProcess` or a handler. `data` reaches every state entered.
	goTo: (target: Name, data: Data?) -> GoTo<Name, Data>,
	--- What a handler returns to take an event without moving, so the outer states do not handle it.
	stay: () -> Stay,

	--- A started machine in the tree's `initial` state and its initial children.
	new: (
		tree: Tree<Context, Event, Name, Data, Record, Info>,
		context: Context,
		options: MachineOptions<Context, Event, Name, Data, Record>?
	) -> Machine<Context, Event, Name, Data, Record, Info>,
	--- A machine put back where a snapshot was taken, without running `onStart`, `record` or hooks. Each state's memory is made again.
	restore: (
		tree: Tree<Context, Event, Name, Data, Record, Info>,
		context: Context,
		snapshot: Snapshot<Name, Data>,
		options: MachineOptions<Context, Event, Name, Data, Record>?
	) -> Machine<Context, Event, Name, Data, Record, Info>,
	--- An empty group, which processes many machines in one call.
	group: () -> Group<Context, Event, Name, Data, Record, Info>,
	--- One machine per region, each from its own tree, all on `context`. A state's name must be used once across the regions.
	parallel: (
		regions: { [string]: Tree<Context, Event, Name, Data, Record, Info> },
		context: Context,
		options: MachineOptions<Context, Event, Name, Data, Record>?
	) -> Parallel<Context, Event, Name, Data, Record, Info>,
	--- A history to give to `new`, keeping the last `limit` entries (16 by default).

	history: (options: HistoryOptions<Name, Record>?) -> History<Name, Record>,
}

return table.freeze(typing)
