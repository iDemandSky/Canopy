---
title: Enemy AI
description: An enemy that idles, chases and attacks its target, and is stunned for a random time when hit.
---

# Enemy AI

An enemy idles until it spots a target, then fights: it chases until it is close, and attacks until it has swung three
times. A hit stuns it for one to two seconds, wherever it was. Every enemy shares one tree and has its own machine.

::: code-group

```luau [ServerStorage/EnemyStates.luau]
const SuperState = require("@SuperState")

export type Context = {
	model: Model,
	target: Model?,
}
export type Event = "spotted" | "lost" | "hit"
export type Name = "idle" | "fighting" | "chasing" | "attacking" | "stunned"

const ATTACK_RANGE = 6

const S = SuperState.setup<<Context, Event, Name, Model, nil>>()

const function distanceTo(context: Context): number
	const target = context.target

	if not target then
		return math.huge
	end

	return (context.model:GetPivot().Position - target:GetPivot().Position).Magnitude
end

const tree = S.tree({
	initial = "idle",
	states = {
		idle = S.state({
			on = {
				spotted = function(context, run, target)
					context.target = target

					return S.goTo("fighting")
				end,
			},
		}),
		fighting = S.state({
			initial = "chasing",
			on = {
				lost = "idle",
				hit = "stunned",
			},
			onEnd = function(context)
				context.target = nil
			end,
			states = {
				chasing = S.state({
					onProcess = function(context)
						return if distanceTo(context) <= ATTACK_RANGE then S.goTo("attacking") else nil
					end,
				}),
				attacking = S.withMemory(function()
					return {
						swings = 0,
						nextSwingAt = 0,
					}
				end):state({
					onProcess = function(context, run, now)
						if distanceTo(context) > ATTACK_RANGE then
							return S.goTo("chasing")
						end

						if now < run.memory.nextSwingAt then
							return nil
						end

						run.memory.swings += 1
						run.memory.nextSwingAt = now + 0.6

						return if run.memory.swings >= 3 then S.goTo("chasing") else nil
					end,
				}),
			},
		}),
		stunned = S.state({
			duration = {
				1,
				2,
			},
			onTimeUp = "idle",
		}),
	},
})

return {
	S = S,
	tree = tree,
}
```

:::

`attacking` counts its swings in its own memory, so each time it is entered the count starts at zero again, with no
reset code. `fighting` clears the target when the enemy leaves it, whether it lost the target or was stunned.

Process every enemy from one loop, and pass one seeded `Random` so the stun lengths can be replayed:

::: code-group

```luau [ServerScriptService/Enemies.server.luau]
const RunService = game:GetService("RunService")
const ServerStorage = game:GetService("ServerStorage")

const SuperState = require("@SuperState")
const EnemyStates = require(ServerStorage.EnemyStates)

const S = EnemyStates.S
const random = Random.new(42)
const machines: { [Model]: SuperState.Machine<EnemyStates.Context, EnemyStates.Event, EnemyStates.Name, Model> } = {}

const function spawnEnemy(model: Model)
	machines[model] = S.new(EnemyStates.tree, {
		model = model,
		target = nil,
	}, {
		at = os.clock(),
		random = random,
	})
end

RunService.Heartbeat:Connect(function()
	const now = os.clock()

	for _, machine in machines do
		machine:process(now)
	end
end)
```

:::
