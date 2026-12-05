---
title: Typing
description: What the analyzer checks, and the types SuperState exports.
outline: [2, 3]
---

# Typing

SuperState is built for the Luau analyzer. Annotate the result of [`setup`](/guide/setup#setup) with its types, and every
state, tree and machine built from it is checked:

::: code-group

```luau [ReplicatedStorage/CharacterStates.luau]
const SuperState = require("@SuperState")

type Context = { health: number }
type Event = "knockedBack" | "landed"
type Name = "free" | "knockedBack" | "flying" | "groundImpact"

const S: SuperState.Setup<Context, Event, Name> = SuperState.setup()
```

:::

| Type | What it is | Where it's checked |
| --- | --- | --- |
| `Context` | The data shared by the whole machine | The first argument of every state function, `S.new`, `machine:getContext()` |
| `Event` | The names of the events the machine can be sent | `machine:send`, the keys of `on` |
| `Name` | The names of the states | `initial`, handlers, `S.goTo`, `machine:goTo`, `machine:isIn`, tree methods |
| `Record` | What a recorded state adds to the [history](/guide/history), optional | What `record` returns, `getRecords`, `endsWith` |

A state's memory takes its type from its [`withMemory`](/guide/setup#withmemory) factory, so `run.memory` is typed
inside that state's own functions.

## What the analyzer reports

- A misspelt state name in a handler, `onTimeUp`, `initial`, `S.goTo` or `machine:goTo`.
- An unknown event in `machine:send`.
- A wrong field in the context or in a state's memory.
- A `record` that returns something other than `Record`, and a sequence of the wrong type given to `endsWith`.
- A table that was not built with `S.state` or `S.withMemory`, used as a state.

::: warning A known gap
A misspelt event **key** inside `on = { ... }` is not reported. The new type solver does not check the keys of a table
literal given to an optional field. The event is then never handled, so test that each event reaches its handler.
:::

## Types

### Run <Badge type="tip" text="Added in 0.1.0" />

```luau
type Run<Memory> = {
	name: string,
	data: any,
	memory: Memory,
	startedAt: number,
	endsAt: number,
	isTimeUp: boolean,
}
```

One stay in a state, made when the state is entered.

| Field | Type | Description |
| --- | --- | --- |
| `name` | `string` | The state's name. |
| `data` | `any` | The data of the `goTo` or event that entered the state. |
| `memory` | `Memory` | The state's own data, from its [`withMemory`](/guide/setup#withmemory) factory, or `nil`. |
| `startedAt` | `number` | When the state was entered. |
| `endsAt` | `number` | When `onTimeUp` runs, or `math.huge` with no `duration`. `onStart` may change it. |
| `isTimeUp` | `boolean` | Whether the time-up has run in this stay. |

### GoTo <Badge type="tip" text="Added in 0.1.0" />

```luau
type GoTo<Name> = {
	identifier: GoToIdentifier,
	target: Name,
	data: any,
}
```

Where a state leads, made with [`S.goTo`](/guide/setup#goto).

### Duration <Badge type="tip" text="Added in 0.1.0" />

```luau
type Duration = number | { number }
```

Seconds, or `{ min, max }` rolled on each entry.

### Handler <Badge type="tip" text="Added in 0.1.0" />

```luau
type Handler<Context, Name, Memory> = Name | (context: Context, run: Run<Memory>, data: any) -> GoTo<Name>?
```

A state's name, or a function that returns a [`GoTo`](#goto), or `nil` to let the outer states handle it. See
[Handlers](/guide/states#handlers).

### State <Badge type="tip" text="Added in 0.1.0" />

```luau
type State<Context, Event, Name>
```

A checked state, made with [`S.state`](/guide/setup#state) or [`S.withMemory`](/guide/setup#withmemory). It has the
fields of its [definition](/guide/states#state-definition), its memory factory, and an `identifier` that only
SuperState sets, so a hand-written table does not type-check as one.

### Other types

These are listed on the page of the API that uses them:

- [`Setup`](/guide/setup#setup-type) and [`MemoryBuilder`](/guide/setup#memorybuilder)
- [`StateDefinition`](/guide/states#state-definition)
- [`TreeDefinition`](/guide/setup#tree) and [`Tree`](/guide/trees)
- [`Machine`](/guide/machines), [`MachineOptions`](/guide/machines#machineoptions) and [`Hooks`](/guide/machines#hooks)
- [`History`](/guide/history), [`HistoryEntry`](/guide/history#historyentry) and [`HistoryOptions`](/guide/history#history)
