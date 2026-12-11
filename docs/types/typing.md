---
title: Typing
description: What the analyzer checks, and the types Canopy exports.
outline: [2, 3]
---

# Typing

Canopy is built for the Luau analyzer. Give [`setup`](/guide/setup#setup) its types, and every state, tree and machine
built from it is checked:

::: code-group

```luau [ReplicatedStorage/CharacterStates.luau]
const Canopy = require("@Canopy")

type Context = { health: number }
type Event = "knockedBack" | "landed"
type Name = "free" | "knockedBack" | "flying" | "groundImpact"

const S = Canopy.setup<<Context, Event, Name, nil, nil>>()
```

:::

| Type | What it is | Where it's checked |
| --- | --- | --- |
| `Context` | The data shared by the whole machine | The first argument of every state function, `S.new`, `machine:getContext()` |
| `Event` | The names of the events the machine can be sent | `machine:send`, the keys of `on` |
| `Name` | The names of the states | `initial`, handlers, `S.goTo`, `machine:goTo`, `machine:isIn`, tree methods |
| `Data` | What events and goTos carry, `nil` when they carry nothing | `machine:send`, `machine:goTo`, `S.goTo`, `run.data`, handler and memory factory arguments |
| `Record` | What a recorded state adds to the [history](/guide/history), `nil` when nothing is recorded | What `record` returns, `getRecords`, `endsWith` |
| `Info` | The fixed data each state may hold in [`info`](/guide/states#info). Left out or `nil` when no state has it | Each state's `info`, `machine:getInfo`, `tree:getInfo` |

Give the first five types, with `nil` for `Data` or `Record` when you don't use them. A type left out of `<< >>` is
not checked. `Info` may be left out when no state has `info`.

A state's memory takes its type from its [`withMemory`](/guide/setup#withmemory) factory, so `run.memory` is typed
inside that state's own functions.

## What the analyzer reports

- A misspelt state name in a handler, `onTimeUp`, `initial`, `S.goTo` or `machine:goTo`.
- An unknown event in `machine:send`, and data of the wrong type sent with it.
- A wrong field in the context or in a state's memory.
- A `record` that returns something other than `Record`, and a sequence of the wrong type given to `endsWith`.
- A table that was not built with `S.state` or `S.withMemory`, used as a state.

::: warning A known gap
A misspelt event **key** inside `on = { ... }` is not reported by the new type solver, which does not check the keys of
a table literal passed to a function. Give [`setup`](/guide/setup#setup) the list of events to close the gap: the type
checker checks the list against `Event`, and `S.state` errors on any `on` key that is not in it, when the module that
builds the tree loads.

```luau
const S = Canopy.setup<<Context, Event, Name, Data, nil>>({
	events = {
		"knockedBack",
		"landed",
	},
})
```
:::


## Types

### Run <Badge type="tip" text="Added in 0.1.0" />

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

### RunInfo <Badge type="tip" text="Added in 0.1.0" />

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

### GoTo <Badge type="tip" text="Added in 0.1.0" />

```luau
type GoTo<Name, Data> = {
	identifier: GoToIdentifier,
	target: Name,
	data: Data?,
}
```

Where a state leads, made with [`S.goTo`](/guide/setup#goto).

### Stay <Badge type="tip" text="Added in 0.1.0" />

```luau
type Stay = {
	identifier: StayIdentifier,
}
```

Takes an event without moving, made with [`S.stay`](/guide/setup#stay).

### Duration <Badge type="tip" text="Added in 0.1.0" />

```luau
type Duration = number | { number }
```

Seconds, or `{ min, max }` rolled on each entry.

### Handler <Badge type="tip" text="Added in 0.1.0" />

```luau
type Handler<Context, Name, Data, Memory> = Name | (context: Context, run: Run<Name, Data, Memory>, data: Data?) -> (GoTo<Name, Data> | Stay)?
```

A state's name, or a function that returns a [`GoTo`](#goto), a [`Stay`](#stay), or `nil` to let the outer states handle it. See
[Handlers](/guide/states#handlers).

### State <Badge type="tip" text="Added in 0.1.0" />

```luau
type State<Context, Event, Name, Data, Record = nil> = {
	identifier: StateIdentifier,
}
```

A checked state, made with [`S.state`](/guide/setup#state) or [`S.withMemory`](/guide/setup#withmemory). Only
Canopy reads its fields, so its type shows only the `identifier` that Canopy sets. A hand-written table has no
identifier, so it does not type-check as a state.

### Other types

These are listed on the page of the API that uses them:

- [`Setup`](/types/states#setup) and [`MemoryBuilder`](/guide/setup#memorybuilder)
- [`StateDefinition`](/types/states#statedefinition)
- [`TreeDefinition`](/guide/setup#tree) and [`Tree`](/guide/trees)
- [`Machine`](/guide/machines), [`MachineOptions`](/types/machines#machineoptions) and [`Hooks`](/types/machines#hooks)
- [`Snapshot` and `SnapshotRun`](/types/machines#snapshot)
- [`TraceEntry`](/types/machines#traceentry)
- [`Group`](/guide/groups)


- [`History`](/guide/history), [`HistoryEntry`](/types/history#historyentry) and [`HistoryOptions`](/guide/history#history)

## All types

Every type Canopy exports, by the page that lists it. Write `Canopy.<Type>` to name one in your own code.

| Page | Types |
| --- | --- |
| [State types](/types/states) | [`Setup`](/types/states#setup), [`SetupOptions`](/types/states#setupoptions), [`MemoryBuilder`](/types/states#memorybuilder), [`StateDefinition`](/types/states#statedefinition), [`State`](/types/states#state), [`TreeDefinition`](/types/states#treedefinition), [`Handler`](/types/states#handler), [`Run`](/types/states#run), [`RunInfo`](/types/states#runinfo), [`GoTo`](/types/states#goto), [`Stay`](/types/states#stay), [`Duration`](/types/states#duration) |
| [Machine types](/types/machines) | [`MachineOptions`](/types/machines#machineoptions), [`Hooks`](/types/machines#hooks), [`SendOptions`](/types/machines#sendoptions), [`Snapshot` and `SnapshotRun`](/types/machines#snapshot), [`TraceEntry`](/types/machines#traceentry), [`Actor`](/types/machines#actor), [`ActorQuery`](/types/machines#actorquery) |
| [History types](/types/history) | [`HistoryOptions`](/types/history#historyoptions), [`HistoryEntry`](/types/history#historyentry) |

The objects Canopy builds are typed too. Their methods are listed in the guide: [`Tree`](/guide/trees),
[`Machine`](/guide/machines), [`Group`](/guide/groups), [`Parallel`](/guide/parallel), [`History`](/guide/history)
and [`Actor`](/guide/actors).
