---
title: Typing
description: How SuperState checks your states, events and data.
---

# Typing

SuperState is built for Luau's type checker. Annotate the result of `setup` with three types, and every state, tree
and machine built from it is checked:

```luau
type Context = { health: number }
type Event = "knockedBack" | "landed"
type Name = "free" | "flying"

const S: SuperState.Setup<Context, Event, Name> = SuperState.setup()
```

| Type | What it is | Where it's checked |
| --- | --- | --- |
| `Context` | The data shared by the whole machine | The first argument of every state function, `S.new`, `machine:getContext()` |
| `Event` | The names of the events the machine can be sent | `machine:send`, the keys of `on` |
| `Name` | The names of the states | `initial`, handlers, `S.goTo`, `machine:goTo`, `machine:isIn`, tree queries |

A state's memory gets its type from its `withMemory` factory, so `run.memory` is typed inside that state's own
functions.

## What the checker reports

- A misspelt state name in a handler, `onTimeUp`, `initial`, `S.goTo` or `machine:goTo`.
- An unknown event in `machine:send`.
- A wrong field in the context or in a state's memory.
- A table that was not built with `S.state` used as a state.

::: warning A known gap
A misspelt event **key** inside `on = { ... }` is not reported. The new type solver does not check the keys of a
table literal given to an optional field. The event is simply never handled, so test that each event reaches its
handler.
:::

## Checking at runtime

Each object SuperState builds carries a private identifier. `SuperState.isState`, `isTree`, `isGoTo` and `isMachine`
check it, and `S.tree` and `S.new` refuse anything that was not built by SuperState.

Without an annotation, `SuperState.setup()` returns builders typed with `any`, so nothing is checked.
