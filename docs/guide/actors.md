---
title: Actors
description: Machines that live on Jecs entities, send each other messages, and are found with Jecs queries.
outline: [2, 3]
---

# Actors

An actor is a machine with two more things:

- a [Jecs](https://github.com/Ukendio/jecs) entity it lives on, whose `Actor` component holds it, and
- a mailbox. `send` puts a message in it, and the message is handled on the actor's next step.

You make an actor the same way you make a machine, with [`S.actor`](#actor) beside `S.new`. Everything a machine does,
an actor does too: `isIn`, `goTo`, `getPath`, `hasTag`, `pause` and the rest work as on any
[machine](/guide/machines).

Because a message waits for the next step, an actor that sends a message from a handler never runs the other actor
inside its own move. Two actors can send each other messages back and forth without either one running inside the
other.

::: code-group

```luau [ReplicatedStorage/World.luau]
const Jecs = require(ReplicatedStorage.Packages.jecs)

return Jecs.world()
```

```luau [ReplicatedStorage/GuardStates.luau]
const Canopy = require("@Canopy")
const world = require(ReplicatedStorage.World)

type Context = { model: Model }
type Event = "spotted" | "lost" | "ready"
type Name = "idle" | "fighting" | "attacking" | "recovering"

const S = Canopy.setup<<Context, Event, Name, nil, nil>>({
	world = world,
})

const tree = S.tree({ ... })

return { S = S, tree = tree }
```

```luau [ServerScriptService/Guards.server.luau]
const RunService = game:GetService("RunService")
const GuardStates = require(ReplicatedStorage.GuardStates)
const world = require(ReplicatedStorage.World)

const actors = Canopy.actors(world)
const attacking = actors:inState("attacking")

const function spawnGuard(model: Model)
	const guard = GuardStates.S.actor(GuardStates.tree, { model = model }, {
		at = os.clock(),
	})

	model.Destroying:Once(function()
		guard:stop()
	end)

	return guard
end

RunService.Heartbeat:Connect(function()
	actors:step(os.clock())

	-- Every guard swinging right now.
	for entity, guard in world:query(actors.Actor):with(attacking) do
		-- ...
	end
end)
```

:::

## Making an actor

### actor <Badge type="tip" text="Added in 0.3.0" />

```luau
S.actor(
	tree: Tree<Context, Event, Name, Data, Record, Info>,
	context: Context,
	options: ActorOptions<Context, Event, Name, Data, Record>?
): Actor<Context, Event, Name, Data, Record, Info>
```

Makes a started actor in the tree's `initial` state, as [`new`](/guide/setup#new) makes a machine, in the world given
to [`setup`](/guide/setup#setup) (`Canopy.world` when it was given none). It sets the `Actor` component of its entity to
the actor and adds it to the world's [`step`](#step).

`options` takes every [machine option](/guide/machines#machineoptions), and:

- `entity: Entity?` — an entity of the world to put the actor on, such as the entity of a character. When it is left
  out, the actor gets a new entity, which is deleted again when the actor stops.

| | Cause | Message |
| --- | --- | --- |
| <Badge type="danger" text="Error" /> | `options.entity` is not alive in the world | `Canopy.actor: 'entity' must be an entity of the world.` |
| <Badge type="danger" text="Error" /> | `options.entity` has a running actor | `Canopy.actor: the entity has an actor already. Stop it first.` |

The errors of [`new`](/guide/setup#new) apply too, starting with `Canopy.actor:`.

### Actor type <Badge type="tip" text="Added in 0.3.0" />

```luau
type Actor<Context, Event, Name, Data, Record = nil, Info = nil> = Machine<Context, Event, Name, Data, Record, Info> & {
	entity: Entity,
	world: World,
}
```

## Messages

### send <Badge type="tip" text="Added in 0.3.0" />

```luau
actor:send(event: Event, data: Data?, at: number?, options: SendOptions?): boolean
S.send(entity: Entity, event: Event, data: Data?, options: SendOptions?): boolean
```

`actor:send` puts the message in the actor's mailbox and returns `false`, because the actor has not moved yet. `at` is
not used: the message is handled at the time of the step that delivers it. `options.buffer` works as on a machine, from
the moment the message is handled.

`S.send` sends to the actor on `entity` in the setup's world. It returns whether there was an actor there to take the
message, so a message to an entity with no actor is dropped and returns `false`.

On each step, the actor first runs its time-ups and `onProcess` as [`process`](/guide/machines#process) does, then
handles its messages in the order they were sent. A message sent while that happens, by the actor itself or by
another actor, waits for the next step.

### process <Badge type="tip" text="Added in 0.3.0" />

```luau
actor:process(now: number): boolean
```

Runs one step of this actor alone: its time-ups, `onProcess` and its messages. Returns whether it moved. Most games step
every actor at once with [`step`](#step) instead.

## The actors of a world

### actors <Badge type="tip" text="Added in 0.3.0" />

```luau
Canopy.actors(world: World?): Actors
```

Returns the actors of `world`, `Canopy.world` by default. The same world always gives the same table.

| | Cause | Message |
| --- | --- | --- |
| <Badge type="danger" text="Error" /> | `world` is not a Jecs world | `Canopy.actors: 'world' must be a Jecs world.` |

### Actor <Badge type="tip" text="Added in 0.3.0" />

```luau
actors.Actor: Entity<Actor<...>>
```

The component that holds each entity's actor. Query it to read the actors with your own components:

```luau
for entity, actor, health in world:query(actors.Actor, Health) do
	-- ...
end
```

### inState <Badge type="tip" text="Added in 0.3.0" />

```luau
actors:inState(name: string): Entity
```

Returns the tag on every actor that is in the state named `name`, or in a state inside it, as
[`isIn`](/guide/machines#isin) reads it. The tag is made on the first call, and the actors already in that state get it
then. From then on, actors get it as they enter the state and lose it as they leave.

Only the names you ask for are tagged, so an actor pays nothing for the states you never query. One tag stands for
the name across every tree in the world. To tell trees apart, add your own component to the query.

```luau
const fighting = actors:inState("fighting")

for entity, actor in world:query(actors.Actor, Boss):with(fighting) do
	-- Every boss that is fighting.
end
```

### step <Badge type="tip" text="Added in 0.3.0" />

```luau
actors:step(now: number): number
```

Steps the world's actors that poll with `onProcess`, that have messages waiting, or whose next duration ended at or
before `now`. It works like [`group:process`](/guide/groups#process), so an actor that is only waiting costs nothing.
Returns how many moved.

An actor is stepped by its world, so it cannot be added to a [group](/guide/groups).

### get <Badge type="tip" text="Added in 0.3.0" />

```luau
actors:get(entity: Entity): Actor?
```

Returns the actor on `entity`, or `nil`.

### send <Badge type="tip" text="Added in 0.3.0" />

```luau
actors:send(entity: Entity, event: any, data: any?, options: SendOptions?): boolean
```

Works like [`S.send`](#send), in this world.

### getSize <Badge type="tip" text="Added in 0.3.0" />

```luau
actors:getSize(): number
```

Returns how many actors are running in the world.

## Stopping

[`stop`](/guide/machines#stop) leaves every state, as on a machine, and then:

- deletes the entity, if the actor made it, or
- removes the `Actor` component and the state tags, if you gave the entity.

The actor also stops by itself when its entity is deleted with `world:delete`, or when its `Actor` component is
removed with `world:remove`. Its `onEnd` functions and `onExit` hooks still run.

### isActor <Badge type="tip" text="Added in 0.3.0" />

```luau
Canopy.isActor(value: unknown): boolean
```

Returns whether `value` was made by `actor`. An actor is a machine too, so `Canopy.isMachine` returns `true` for it.
