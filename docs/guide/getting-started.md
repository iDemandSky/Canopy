---
title: Getting started
description: Install SuperState and build your first machine.
---

# Getting started

SuperState is a hierarchical state machine. You build a tree of states once, then make one machine per owner from it.

::: warning In development
SuperState is in early development and has not been published yet. Its API may still change.
:::

## Install

SuperState is one package, on Ember, pesde, and Wally.

::: code-group

```sh [Ember]
embr add idemandsky/superstate
```

```sh [pesde]
pesde add idemandsky/superstate
```

```toml [wally.toml]
[dependencies]
SuperState = "idemandsky/superstate@0.1.0"
```

:::

## Require the library

::: code-group

```luau [ReplicatedStorage/CharacterStates.luau]
const SuperState = require("@SuperState")
```

:::

## Name your types

Call [`setup`](/guide/setup#setup) once per kind of machine, with its types between `<<` and `>>`: the context every
state can read, the events the machine can be sent, the names of its states, the data events carry, and what the
[history](/guide/history) records. Pass `nil` for the last two when you don't use them. Everything built with `S` is
then checked against these types.

::: code-group

```luau [ReplicatedStorage/CharacterStates.luau]
const SuperState = require("@SuperState")

export type Context = { health: number }
export type Event = "knockedBack" | "landed"
export type Name = "free" | "knockedBack" | "flying" | "groundImpact"

const S = SuperState.setup<<Context, Event, Name, nil, nil>>()
```

:::

## Build a tree

A tree lists the outermost states and the one to start in. A state with children names its own `initial` child.

::: code-group

```luau [ReplicatedStorage/CharacterStates.luau]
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
			on = {
				knockedBack = "knockedBack",
			},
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

return {
	S = S,
	tree = tree,
}
```

:::

`knockedBack` handles being knocked back again for both of its children, so neither `flying` nor `groundImpact` needs
its own handler.

## Make a machine

Make one machine per owner with [`S.new`](/guide/setup#new), and call [`process`](/guide/machines#process) with the
current time, for example each frame. A machine reads no clock itself.

::: code-group

```luau [ServerScriptService/Characters.server.luau]
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const RunService = game:GetService("RunService")

const CharacterStates = require(ReplicatedStorage.CharacterStates)

const S = CharacterStates.S

const machine = S.new(CharacterStates.tree, {
	health = 100,
}, {
	at = os.clock(),
})

machine:send("knockedBack") -- free > knockedBack > flying
machine:send("landed") -- knockedBack > groundImpact

RunService.Heartbeat:Connect(function()
	machine:process(os.clock()) -- back to free once 0.8 seconds have passed
end)
```

:::

## Next steps

- [Setup](/guide/setup) covers `setup` and every builder it returns.
- [States](/guide/states) covers handlers, timed states, memory, and the order functions run in.
- [Machines](/guide/machines) covers sending events, processing, and hooks.
- [Trees](/guide/trees) covers questions about a tree and checking objects.
- [Typing](/guide/typing) covers what the analyzer checks.
