---
title: State types
description: The types of setup, states, trees, handlers and runs.
outline: [2, 3]
---

# State types

These are the types of what [`setup`](/guide/setup) builds. Each one is exported by Canopy, so write
`Canopy.StateDefinition<...>` to name it in your own code.

## Setup <Badge type="tip" text="Added in 0.1.0" /> <Badge type="warning" text="Changed in 0.2.0" />

`Info` was added in 0.2.0.

```luau
type Setup<Context, Event, Name, Data, Record = nil, Info = nil> = {
	state: (definition: StateDefinition<Context, Event, Name, Data, nil, Record, Info>) -> State<Context, Event, Name, Data, Record>,
	withMemory: <Memory>(factory: (context: Context, data: Data?) -> Memory) -> MemoryBuilder<Context, Event, Name, Data, Memory, Record, Info>,
	tree: (definition: TreeDefinition<Context, Event, Name, Data, Record>) -> Tree<Context, Event, Name, Data, Record, Info>,
	goTo: (target: Name, data: Data?) -> GoTo<Name, Data>,
	stay: () -> Stay,
	new: (tree: Tree<Context, Event, Name, Data, Record, Info>, context: Context, options: MachineOptions<Context, Event, Name, Data, Record>?) -> Machine<Context, Event, Name, Data, Record, Info>,
	restore: (tree: Tree<Context, Event, Name, Data, Record, Info>, context: Context, snapshot: Snapshot<Name, Data>, options: MachineOptions<Context, Event, Name, Data, Record>?) -> Machine<Context, Event, Name, Data, Record, Info>,
	actor: (tree: Tree<Context, Event, Name, Data, Record, Info>, context: Context, options: MachineOptions<Context, Event, Name, Data, Record>?) -> Actor<Context, Event, Name, Data, Record, Info>,
	send: (id: number, event: Event, data: Data?, options: SendOptions?) -> boolean,
	group: () -> Group<Context, Event, Name, Data, Record, Info>,
	parallel: (regions: { [string]: Tree<Context, Event, Name, Data, Record, Info> }, context: Context, options: MachineOptions<Context, Event, Name, Data, Record>?) -> Parallel<Context, Event, Name, Data, Record, Info>,
	history: (options: HistoryOptions<Name, Record>?) -> History<Name, Record>,
}
```

What [`setup`](/guide/setup#setup) returns. The six types are described on the [Typing](/types/typing) page. Each
builder is listed on the [Setup](/guide/setup) page, except [`history`](/guide/history#history) on the History page,
[`group`](/guide/groups#group) on the Groups page, [`parallel`](/guide/parallel#parallel) on the Parallel regions page,
and [`actor`](/guide/actors#actor) and [`send`](/guide/actors#send) on the Actors page.

## SetupOptions <Badge type="tip" text="Added in 0.1.0" />

```luau
type SetupOptions<Event> = {
	events: { Event },
	tags: { string }?,
}
```

What [`setup`](/guide/setup#setup) is given.

| Field | Type | Description |
| --- | --- | --- |
| `events` | `{ Event }` | Every event of the machine. Each `on` key is checked against it when the state is built, and `send` warns once about an event outside it. |
| `tags` | `{ string }?` | Every [tag](/guide/states#tags) a state may have. Each state's `tags` are checked against it, and `hasTag` warns once about a tag outside it. |

## MemoryBuilder <Badge type="tip" text="Added in 0.1.0" />

```luau
type MemoryBuilder<Context, Event, Name, Data, Memory, Record = nil, Info = nil> = {
	state: (self, definition: StateDefinition<Context, Event, Name, Data, Memory, Record, Info>) -> State<Context, Event, Name, Data, Record>,
}
```

A state builder whose memory type is set, made by [`S.withMemory`](/guide/setup#withmemory). See
[`MemoryBuilder:state`](/guide/setup#memorybuilder).

## StateDefinition <Badge type="tip" text="Added in 0.1.0" /> <Badge type="warning" text="Changed in 0.2.0" />

The fields of a state, as given to [`S.state`](/guide/setup#state) and
[`MemoryBuilder:state`](/guide/setup#memorybuilder). Each is explained on the [States](/guide/states) page.
`info` was added in 0.2.0, with the `Info` type.

```luau
type StateDefinition<Context, Event, Name, Data, Memory, Record, Info = nil> = {
	states: { [Name]: State<Context, Event, Name, Data, Record> }?,
	initial: Name?,
	duration: Duration?,
	on: { [Event]: Handler<Context, Name, Data, Memory> }?,
	onTimeUp: Handler<Context, Name, Data, Memory>?,
	onStart: ((context: Context, run: Run<Name, Data, Memory>) -> ())?,
	onProcess: ((context: Context, run: Run<Name, Data, Memory>, now: number) -> (GoTo<Name, Data> | Stay)?)?,
	onEnd: ((context: Context, run: Run<Name, Data, Memory>) -> ())?,
	record: ((context: Context, run: Run<Name, Data, Memory>) -> Record)?,
	remember: boolean?,
	cooldown: number?,
	canEnter: ((context: Context, data: Data?) -> boolean)?,
	timeline: { [number]: (context: Context, run: Run<Name, Data, Memory>) -> () }?,
	tags: { string }?,
	info: Info?,
}
```

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `states` | `{ [Name]: State }?` | `nil` | The child states. A state with children is a parent state. |
| `initial` | `Name?` | `nil` | The child entered with the state. Required when it has `states`. |
| `duration` | [`Duration`](#duration)`?` | `nil` | How long until `onTimeUp`. See [Timed states](/guide/states#timed-states). |
| `on` | `{ [Event]: Handler }?` | `nil` | The [handler](/guide/states#handlers) for each event this state handles. |
| `onTimeUp` | [`Handler`](#handler)`?` | `nil` | Handles the end of `duration`, in this state or a child. |
| `onStart` | `(context, run) -> ()` | `nil` | Runs when the state is entered. |
| `onProcess` | `(context, run, now) -> (GoTo \| Stay)?` | `nil` | Runs on each [`process`](/guide/machines#process). Return a `goTo` to move. `stay` and `nil` both let the next `onProcess` run. |
| `onEnd` | `(context, run) -> ()` | `nil` | Runs when the state is left. |
| `record` | `(context, run) -> Record` | `nil` | Adds each entry to the machine's [history](/guide/history#recording-a-state). |
| `remember` | `boolean?` | `false` | Enters the child it was last in, rather than `initial`. See [Remembering a child](/guide/states#remembering-a-child). |
| `cooldown` | `number?` | `nil` | Seconds after leaving before it can be entered again. See [Cooldowns](/guide/states#cooldowns). |
| `canEnter` | `(context, data) -> boolean` | `nil` | Whether the state may be entered. See [Entry conditions](/guide/states#entry-conditions). |
| `timeline` | `{ [number]: (context, run) -> () }?` | `nil` | Functions run at set seconds into the state. See [Timelines](/guide/states#timelines). |
| `tags` | `{ string }?` | `nil` | Names the state, and every state inside it, has. See [Tags](/guide/states#tags). |
| `info` | `Info?` | `nil` | Fixed data about the state, shared by every machine. See [Info](/guide/states#info). |

The functions get:

- `context: Context` — the machine's context.
- `run: Run<Name, Data, Memory>` — this stay in the state. See [Run](#run).
- `now: number` — the time passed to `process`.

## State <Badge type="tip" text="Added in 0.1.0" />

```luau
type State<Context, Event, Name, Data, Record = nil> = {
	identifier: StateIdentifier,
}
```

A checked state, made with [`S.state`](/guide/setup#state) or [`S.withMemory`](/guide/setup#withmemory). Only
Canopy reads its fields, so its type shows only the `identifier` that Canopy sets. A hand-written table has no
identifier, so it does not type-check as a state.

## TreeDefinition <Badge type="tip" text="Added in 0.1.0" />

```luau
type TreeDefinition<Context, Event, Name, Data, Record = nil> = {
	initial: Name,
	states: { [Name]: State<Context, Event, Name, Data, Record> },
}
```

A tree as given to [`S.tree`](/guide/setup#tree): the outermost state a machine starts in, and the outermost states.
The checked [`Tree`](/guide/trees) it returns is described on the Trees page.

## Handler <Badge type="tip" text="Added in 0.1.0" />

```luau
type Handler<Context, Name, Data, Memory> = Name | (context: Context, run: Run<Name, Data, Memory>, data: Data?) -> (GoTo<Name, Data> | Stay)?
```

A state's name, or a function that returns a [`GoTo`](#goto), a [`Stay`](#stay), or `nil` to let the outer states handle it. See
[Handlers](/guide/states#handlers).

## Run <Badge type="tip" text="Added in 0.1.0" />

```luau
type Run<Name, Data, Memory> = {
	name: Name,
	data: Data?,
	memory: Memory,
	startedAt: number,
	endsAt: number,
	isTimeUp: boolean,
}
```

One stay in a state, as that state's own functions see it, made when the state is entered.

| Field | Type | Description |
| --- | --- | --- |
| `name` | `Name` | The state's name. |
| `data` | `Data?` | The data of the `goTo` or event that entered the state, `nil` when there was none. |
| `memory` | `Memory` | The state's own data, from its [`withMemory`](/guide/setup#withmemory) factory, or `nil`. |
| `startedAt` | `number` | When the state was entered. |
| `endsAt` | `number` | When `onTimeUp` runs, or `math.huge` with no `duration`. `onStart` may change it. |
| `isTimeUp` | `boolean` | Whether the time-up has run in this stay. |

## RunInfo <Badge type="tip" text="Added in 0.1.0" />

```luau
type RunInfo<Name, Data> = {
	name: Name,
	data: Data?,
	startedAt: number,
	endsAt: number,
	isTimeUp: boolean,
}
```

The same stay as code outside the state sees it, from [`getRun`](/guide/machines#getrun) and the
[hooks](/types/machines#hooks). A state's memory is its own, so it is left out.

## GoTo <Badge type="tip" text="Added in 0.1.0" />

```luau
type GoTo<Name, Data> = {
	identifier: GoToIdentifier,
	target: Name,
	data: Data?,
}
```

Where a state leads, made with [`S.goTo`](/guide/setup#goto).

## Stay <Badge type="tip" text="Added in 0.1.0" />

```luau
type Stay = {
	identifier: StayIdentifier,
}
```

Takes an event without moving, made with [`S.stay`](/guide/setup#stay).

## Duration <Badge type="tip" text="Added in 0.1.0" />

```luau
type Duration = number | { number }
```

Seconds, or `{ min, max }` rolled on each entry.
