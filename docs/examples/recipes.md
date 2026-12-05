---
title: Recipes
description: Short answers to common jobs, such as testing with exact times, reacting to a group of states, and passing data into a state.
---

# Recipes

Short solutions to jobs that come up with most machines. Each one stands on its own, so copy the one you need. They use
the tree from the [Character](/examples/character) example.

## Test with exact times

A machine reads no clock, so a test passes the times itself. Start the machine at `0` and process it at any moment.

::: code-group

```luau [tests/Character.spec.luau]
const ReplicatedStorage = game:GetService("ReplicatedStorage")

const CharacterStates = require(ReplicatedStorage.CharacterStates)

const S = CharacterStates.S

const machine = S.new(CharacterStates.tree, {
	humanoid = Instance.new("Humanoid"),
	move = nil,
}, {
	at = 0,
})

machine:send("knockedBack", nil, 0)
machine:send("landed", nil, 1)
machine:process(1.5)
assert(machine:isIn("groundImpact"), "still on the ground")
machine:process(1.8)
assert(machine:isIn("free"), "up again at 1.8")
```

:::

## React to a group of states

Ask about the superstate instead of listing its children. `isIn` is true for a state and every state inside it.

::: code-group

```luau [ReplicatedStorage/CanJump.luau]
return function(machine): boolean
	const isBusy = machine:isIn("usingMove")
	const isKnockedBack = machine:isIn("knockedBack")

	return not isBusy and not isKnockedBack
end
```

:::

## Pass data into a state

The data of `send` or `goTo` reaches every state the move enters, as `run.data`. A memory factory gets it too, so a
state can keep what it was entered with.

::: code-group

```luau [ReplicatedStorage/CharacterStates.luau]
const usingMove = S.withMemory(function(context, moveName)
	return {
		moveName = moveName,
	}
end):state({
	initial = "windUp",
	states = {
		-- ...
	},
})
```

:::

## Replicate the state

Use the `onChanged` hook to tell clients about each move, once per move instead of once per state entered.

::: code-group

```luau [ServerScriptService/Characters.server.luau]
const machine = S.new(CharacterStates.tree, context, {
	at = os.clock(),
	hooks = {
		onChanged = function(context, path)
			context.humanoid:SetAttribute("StatePath", table.concat(path, "/"))
		end,
	},
})
```

:::

## Stop a machine with its owner

A stopped machine leaves every state, running each `onEnd`, so cleanup in `onEnd` runs when the owner goes away too.

::: code-group

```luau [ServerScriptService/Characters.server.luau]
model.Destroying:Once(function()
	machine:stop()
end)
```

:::
