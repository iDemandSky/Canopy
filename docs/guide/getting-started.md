---
title: Getting started
description: Install SuperState and build your first machine.
---

# Getting started

::: warning In development
SuperState is in early development and is not published yet. Its API may change.
:::

## Install

::: code-group

```sh [Ember]
embr add idemandsky/superstate
```

```sh [pesde]
pesde add idemandsky/superstate
```

```toml [Wally]
[dependencies]
SuperState = "idemandsky/superstate@0.1.0"
```

:::

## Your first machine

Name the machine's types once with `setup`. Every state, tree and machine built with `S` is then checked against them.
See [Typing](/guide/typing).

```luau
const SuperState = require("@packages/SuperState")

type Context = { health: number }
type Event = "knockedBack" | "landed"
type Name = "free" | "knockedBack" | "flying" | "groundImpact"

const S: SuperState.Setup<Context, Event, Name> = SuperState.setup()

const tree = S.tree({
	initial = "free",
	states = {
		free = S.state({
			on = {
				knockedBack = "knockedBack",
			},
		}),
		knockedBack = S.state({
			initial = "flying",
			states = {
				flying = S.state({
					on = {
						landed = "groundImpact",
					},
				}),
				groundImpact = S.state({
					duration = 0.8,
					onTimeUp = "free",
				}),
			},
		}),
	},
})

const machine = S.new(tree, {
	health = 100,
}, {
	at = os.clock(),
})

machine:send("knockedBack") -- free > knockedBack > flying
machine:send("landed") -- knockedBack > groundImpact
machine:process(os.clock()) -- back to free once 0.8 seconds have passed
```

Build the tree once and share it. Make one machine per owner, and call `process` with the current time, for example each
frame. The machine reads no clock itself.

## How a machine moves

- **Events** go to the innermost state first, then outwards. The first state with a handler for the event decides. A
  handler is a state's name, or a function that returns `S.goTo(name, data)` to move or `nil` to pass the event on.
- **`process(now)`** runs `onTimeUp` for every state whose `duration` has passed, then each `onProcess` from the
  outermost state in. The first `goTo` returned moves the machine, and it repeats until nothing moves.
- **A move** leaves the states the current and target paths don't share, innermost first (`onEnd`), then enters down
  to the target and its `initial` children (`onStart`).
- **`goTo` and `send` called during a move** are queued and run after it.

## A state's own memory

`withMemory` gives a state data of its own, made fresh on each entry and dropped when it leaves. Its type is inferred
from what the factory returns.

```luau
const attacking = S.withMemory(function(context, data)
	return {
		hits = 0,
		target = data,
	}
end):state({
	onProcess = function(context, run, now)
		run.memory.hits += 1 -- typed as number

		return nil
	end,
})
```

Data shared by every state, or that must outlive a stay, belongs in the context instead.
