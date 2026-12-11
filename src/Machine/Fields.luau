-- The internal types of a machine, shared by the modules that make up `Machine`.
const Identifier = require("../Identifier")
const Tree = require("../Tree")
const Types = require("../Types")

export type Run = Types.Run<string, any, any>
export type GoTo = Types.GoTo<string, any>
export type State = Tree.BuiltState
export type TraceEntry = Types.TraceEntry<any, string, any>

-- The next cue of a run's timeline: its place in the state's `cues`, and when it runs.
export type NextCue = { index: number, at: number }

-- A `send` or `goTo` called while the machine moves, run once it has finished.
export type Queued = {
	event: any?,
	target: string?,
	data: any,
	at: number,
	buffer: number?,
}

-- An event no state took, sent with a `buffer`, tried again until `expiresAt`.
export type Buffered = { event: any, data: any, expiresAt: number }

-- A function given to `onEnter`, `onExit`, `onChanged` or `onEvent`, until its disconnect is called.
export type Listener = { call: (...any) -> (), isConnected: boolean }

export type Fields = {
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
	-- When the durations were frozen, by the machine's own `pause` or its group's, `nil` while running.
	pausedAt: number?,
	-- Whether the machine's own `pause` holds it, and whether its group's does. It runs again once neither does.
	isOwnerPaused: boolean?,
	isGroupPaused: boolean?,
	-- How fast durations run, the machine's own scale times its group's, `nil` for 1.
	timeScale: number?,
	-- The group's scale and the machine's own, kept apart only while the group's is not 1. Without a group scale, `timeScale` is the machine's own.
	groupTimeScale: number?,
	ownTimeScale: number?,
	-- How many trace entries to keep, `nil` to keep none.
	traceLimit: number?,
	-- The last `traceLimit` events and time-ups, oldest first.
	trace: { TraceEntry }?,
	-- The group that processes this machine, told each time `nextEndsAt` or `isPolling` is read again.
	group: any?,
	-- The machines of its group in each state name a query has asked for, shared with the group, so entering or leaving a state updates them. `nil` outside a group.
	indexOf: { [string]: { [any]: boolean } }?,
	-- The next cue of each run whose state has a timeline with cues left. Made by the first state entered with one.
	cueOf: { [Run]: NextCue }?,
	-- The events kept to try again, oldest first. Made by the first event kept.
	buffer: { Buffered }?,
	-- The hooks given in the options, kept while listeners are connected, because `hooks` then calls the listeners too. Made by the first listener.
	givenHooks: Types.Hooks<any, any, any, any>?,
	-- The connected listeners of each hook, by the hook's name. Made by the first listener.
	listenersOf: { [string]: { Listener } }?,
}

-- A machine as its own functions read it. The public `Types.Machine` is the face callers see.
export type Self = Fields

return table.freeze({})
