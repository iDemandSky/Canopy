---
title: States
description: Define a state's children, handlers, timer, memory and functions, and the order they run in.
outline: [2, 3]
---

# States

A state is built with [`S.state`](/guide/setup#state), or with [`S.withMemory`](/guide/setup#withmemory) when it keeps
data of its own. Every field is optional. The fields, with their types and defaults, are listed under
[`StateDefinition`](/types/states#statedefinition); the sections below explain each one.

The examples on this page use this setup:

::: code-group

```luau [ReplicatedStorage/EnemyStates.luau]
const Canopy = require("@Canopy")

type Context = { model: Model, target: Model? }
type Event = "spotted" | "lost" | "hit"
type Name = "idle" | "fighting" | "chasing" | "attacking" | "stunned"

const S = Canopy.setup<<Context, Event, Name, Model, nil>>()
```

:::

## Nested states

A state with `states` holds other states, and its `initial` names the child entered with it. While a child is active,
its parent state is active too, so `machine:isIn("fighting")` is true while the machine is in `attacking`.

Names are used once in the whole tree, not once per parent, so `machine:goTo("attacking")` always means one state.

::: code-group

```luau [ReplicatedStorage/EnemyStates.luau]
const fighting = S.state({
	initial = "chasing",
	on = {
		lost = "idle",
		hit = "stunned",
	},
	states = {
		chasing = S.state({}),
		attacking = S.state({}),
	},
})
```

:::

`lost` and `hit` are handled by `fighting`, so they work the same in `chasing` and `attacking`.

## Handlers

A handler decides what an event does. It is one of:

- **A state's name.** The machine moves to that state.
- **A function** `(context: Context, run: Run<Name, Data, Memory>, data: Data?) -> (GoTo<Name, Data> | Stay)?`.
  Return [`S.goTo(name, data)`](/guide/setup#goto) to move, [`S.stay()`](/guide/setup#stay) to take the event without
  moving, or `nil` to pass the event on to the outer states.

An event goes to the innermost active state first, then to each parent state outwards. The first state whose handler
takes it decides, and the states outside it never see the event. An event that no state takes does nothing.

::: code-group

```luau [ReplicatedStorage/EnemyStates.luau]
const chasing = S.state({
	on = {
		-- Only a hit from the target interrupts the chase; any other hit goes up to `fighting`.
		hit = function(context, run, attacker)
			return if attacker == context.target then S.goTo("attacking") else nil
		end,
		-- A taunt is ignored while chasing, so `fighting` never sees it.
		taunted = function(context, run)
			context.angerLevel += 1

			return S.stay()
		end,
	},
})
```

:::

## Timed states

A state with a `duration` runs `onTimeUp` once it has lasted that long. `duration` is seconds, or `{ min, max }`, rolled
again on each entry. The end time is `run.endsAt`, which `onStart` may change.

`onTimeUp` is a [handler](#handlers), and it passes outwards like an event: when a timed child has no `onTimeUp`, its
parent state's handler takes it. The time-up happens at `run.endsAt`, not at the later time `process` noticed it, so the
state entered starts at the exact end.

::: code-group

```luau [ReplicatedStorage/EnemyStates.luau]
const stunned = S.state({
	duration = {
		1,
		2,
	},
	onTimeUp = "fighting",
})
```

:::

## Timelines

A state's `timeline` runs functions at set seconds after the state is entered, such as the frames of an attack: a sound
at the start, a hitbox at 0.2 seconds, a trail at 0.35. Each function runs once per entry, from
[`process`](/guide/machines#process), and only while the machine is still in the state.

::: code-group

```luau [ReplicatedStorage/CharacterStates.luau]
const slash = S.state({
	duration = 0.6,
	onTimeUp = "free",
	timeline = {
		[0] = function(context)
			context.sounds.Slash:Play()
		end,
		[0.2] = function(context, run)
			context.spawnHitbox(run.data)
		end,
		[0.35] = function(context)
			context.trail.Enabled = false
		end,
	},
})
```

:::

- A `process` runs every function whose time has come since the last one, in order of time, so a slow frame does not
  skip any. A function at `0` runs on the first `process` after the state is entered.
- A function at the same time as the end of `duration` runs before `onTimeUp`. One after it runs only if the time-up does
  not move the machine.
- The times follow [pausing and the time scale](/guide/machines#pausing-and-slowing), as `duration` does, and are kept in
  a [snapshot](/guide/machines#snapshots).
- A timeline's functions are for side effects. To move, send an event or call `goTo` from one: the move happens once the
  functions due have run.

| | Cause | Message |
| --- | --- | --- |
| <Badge type="danger" text="Error" /> | A key of `timeline` is not a number of 0 or more, or a value is not a function | `Canopy.state: 'timeline' maps seconds (0 or more) to functions.` |

## Remembering a child

A parent state with `remember = true` enters the child it was last in, rather than its `initial` child. Use it for
something that an interruption should resume, such as a three-step attack cut off by a stun. The remembered child is
used whenever the parent state is entered without a deeper target, including when it is entered again while the machine
is in it. A move that names a child goes to that child.

Each machine remembers on its own. [`forget`](/guide/machines#forget) clears what a state remembers, so it enters
`initial` again.

::: code-group

```luau [ReplicatedStorage/CharacterStates.luau]
const attacking = S.state({
	initial = "first",
	remember = true,
	on = {
		stunned = "stunned",
	},
	states = {
		first = S.state({
			on = {
				next = "second",
			},
		}),
		second = S.state({}),
	},
})
```

:::

## Cooldowns

A state with a `cooldown` cannot be entered again until that many seconds after it was left. A move that would enter it,
at any depth, is refused and changes nothing:

- an event or time-up handler that leads to it passes the event on to the outer states, as if the state had no
  handler, so an outer state can offer a fallback;
- [`goTo`](/guide/machines#goto) returns `false`;
- a `goTo` returned from `onProcess` is ignored, and the next `onProcess` runs.

Entering the state the machine is already in counts as entering it, so a skill with a cooldown cannot be restarted by
sending its event again. The cooldown is measured with the time of the move, and runs in real time: [pausing or slowing
the machine](/guide/machines#pausing-and-slowing) does not stretch it. Read it with
[`isCoolingDown`](/guide/machines#iscoolingdown), and end it early with [`resetCooldown`](/guide/machines#resetcooldown).

::: code-group

```luau [ReplicatedStorage/CharacterStates.luau]
const dashing = S.state({
	cooldown = 2,
	duration = 0.5,
	onTimeUp = "walking",
})
```

:::

## Entry conditions

A state's `canEnter` decides whether it may be entered, from the context and the data the move carries. A move it
refuses is refused as a [cooldown](#cooldowns) refuses one: nothing changes, an event passes on to the outer states,
and `goTo` returns `false`. Use it for a cost or a requirement that lives in the context, such as stamina for an attack
or a target in range.

It runs for every state the move would enter, including the children entered by `initial` and the state the machine is
already in when the move enters it again. It also runs from [`canSend`](/guide/machines#cansend), so it should only read,
not change anything.

::: code-group

```luau [ReplicatedStorage/CharacterStates.luau]
const free = S.state({
	on = {
		-- Without stamina the attack is refused, and `free` stays.
		attack = "attacking",
	},
})

const attacking = S.state({
	canEnter = function(context)
		return context.stamina >= 10
	end,
	onStart = function(context)
		context.stamina -= 10
	end,
})
```

:::

| | Cause | Message |
| --- | --- | --- |
| <Badge type="danger" text="Error" /> | `canEnter` is not a function | `Canopy.state: 'canEnter' must be a function.` |

## Tags

A state's `tags` name what the machine may do, or what it is, while in that state or any state inside it. Ask with
[`hasTag`](/guide/machines#hastag) rather than listing states: the code that reads a tag does not change when a state is
added or renamed.

::: code-group

```luau [ReplicatedStorage/CharacterStates.luau]
const tree = S.tree({
	initial = "free",
	states = {
		free = S.state({
			tags = { "canMove", "canAttack" },
		}),
		stunned = S.state({
			initial = "dazed",
			tags = { "isHurt" },
			states = {
				-- Has `isHurt` from `stunned`, and `canMove` of its own.
				dazed = S.state({
					tags = { "canMove" },
				}),
				frozen = S.state({}),
			},
		}),
	},
})
```

```luau [StarterPlayerScripts/Movement.client.luau]
humanoid.WalkSpeed = if machine:hasTag("canMove") then 16 else 0
```

:::

The type checker does not check tags. Give [`setup`](/guide/setup#setup) the list of every tag to have each state's tags
checked when it is built, and `hasTag` warn about a tag outside the list.

| | Cause | Message |
| --- | --- | --- |
| <Badge type="danger" text="Error" /> | `tags` holds something that is not a string | `Canopy.state: 'tags' must be a list of tag names.` |
| <Badge type="danger" text="Error" /> | `tags` holds a tag not in the setup's `tags` | `Canopy.state: '<tag>' is not one of the tags given to setup.` |

## Info <Badge type="tip" text="Added in 0.2.0" />

A state's `info` holds fixed values about it, such as an animation, a walk speed or a label for the UI. It is set once
when the tree is built and shared by every machine made from the tree, so treat it as read-only. Its type is the
`Info` given to [`setup`](/guide/setup#setup).

Read it with [`machine:getInfo`](/guide/machines#getinfo) for the state the machine is in, or with
[`tree:getInfo`](/guide/trees#getinfo) for any state. A state without `info` takes that of the nearest state holding
it, so an outer state gives a default and an inner state replaces it. The tables are not merged: the innermost `info`
is used whole.

::: code-group

```luau [ReplicatedStorage/CharacterStates.luau]
type Info = { walkSpeed: number, animation: string? }

const S = Canopy.setup<<Context, Event, Name, nil, nil, Info>>()

const tree = S.tree({
	initial = "grounded",
	states = {
		grounded = S.state({
			initial = "standing",
			info = {
				walkSpeed = 16,
			},
			states = {
				-- Has the info of `grounded`.
				standing = S.state({}),
				crouching = S.state({
					info = {
						walkSpeed = 8,
						animation = "crouch",
					},
				}),
			},
		}),
	},
})
```

```luau [StarterPlayerScripts/Movement.client.luau]
const info = machine:getInfo()

humanoid.WalkSpeed = if info then info.walkSpeed else 0
```

:::

To ask whether the machine is in a kind of state, use [tags](#tags) rather than a name kept in `info`: `info` is for
values, `hasTag` for questions.

## Memory

A state built with
 [`withMemory`](/guide/setup#withmemory) has `run.memory`, made by its factory on each entry, before
`onStart`, and dropped when the state is left. Without a factory, `run.memory` is `nil`.

Memory is the state's own. A child cannot read its parent state's memory through its own `run`. Data that several states
share, or that must outlive a stay, belongs in the context.

## Order of a move

When the machine moves, each state it leaves runs, innermost first:

1. its `onEnd`,
2. the machine's [`onExit`](/types/machines#hooks) hook.

Then each state it enters runs, outermost first:

1. its memory factory,
2. its `record`, when the machine has a [history](/guide/history),
3. its `onStart`,
4. the machine's [`onEnter`](/types/machines#hooks) hook.

After the move, the machine's [`onChanged`](/types/machines#hooks) hook runs once. A `goTo` or `send` called from any of
these functions waits until the move has finished.
