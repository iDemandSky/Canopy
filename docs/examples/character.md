---
title: Character
description: A player character that uses moves in phases and can be knocked back out of any of them.
---

# Character

A character is free, using a move, or knocked back. A move runs through three timed phases, and being knocked back
interrupts any of them. The superstates hold the handlers their children share, so each phase only says where it goes
next.

::: code-group

```luau [ReplicatedStorage/CharacterStates.luau]
const SuperState = require("@SuperState")

export type Context = {
	humanoid: Humanoid,
	move: string?,
}
export type Event = "moveStarted" | "moveCancelled" | "knockedBack" | "hitWall" | "landed"
export type Name =
	"free"
	| "usingMove"
	| "windUp"
	| "active"
	| "recovery"
	| "knockedBack"
	| "flying"
	| "wallImpact"
	| "groundImpact"

const S: SuperState.Setup<Context, Event, Name> = SuperState.setup()

const tree = S.tree({
	initial = "free",
	states = {
		free = S.state({
			on = {
				knockedBack = "knockedBack",
				moveStarted = "usingMove",
			},
		}),
		usingMove = S.state({
			initial = "windUp",
			on = {
				knockedBack = "knockedBack",
				moveCancelled = "free",
			},
			onStart = function(context, run)
				context.move = run.data
			end,
			onEnd = function(context)
				context.move = nil
			end,
			states = {
				windUp = S.state({
					duration = 0.3,
					onTimeUp = "active",
				}),
				active = S.state({
					duration = 0.2,
					onTimeUp = "recovery",
				}),
				recovery = S.state({
					duration = 0.4,
					onTimeUp = "free",
				}),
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
						hitWall = "wallImpact",
						landed = "groundImpact",
					},
				}),
				wallImpact = S.state({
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

Start a move with its name as the event's data. `usingMove` keeps it in the context while any phase runs, and clears
it when the move ends, however it ends.

::: code-group

```luau [ServerScriptService/Characters.server.luau]
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const RunService = game:GetService("RunService")

const CharacterStates = require(ReplicatedStorage.CharacterStates)

const S = CharacterStates.S

const function track(humanoid: Humanoid)
	const machine = S.new(CharacterStates.tree, {
		humanoid = humanoid,
		move = nil,
	}, {
		at = os.clock(),
		hooks = {
			onEnter = function(context, name)
				context.humanoid:SetAttribute("State", name)
			end,
		},
	})

	const connection = RunService.Heartbeat:Connect(function()
		machine:process(os.clock())
	end)

	humanoid.Died:Once(function()
		connection:Disconnect()
		machine:stop()
	end)

	return machine
end

return track
```

:::

`machine:send("moveStarted", "uppercut")` enters `usingMove`, then `windUp`. `machine:send("knockedBack")` during any
phase leaves the phase and `usingMove`, and enters `knockedBack` and `flying`.
