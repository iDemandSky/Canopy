---
title: Actors
description: Machines with an id and a mailbox, stepped together and found with queries.
outline: [2, 3]
---

# Actors

An actor is a machine with two more things:

- an id, a number no other actor has had since the game started, and
- a mailbox. `send` puts a message in it, and the message is handled on the actor's next step.

You make an actor the same way you make a machine, with [`S.actor`](#actor) beside `S.new`. Everything a machine does,
an actor does too: `isIn`, `goTo`, `getPath`, `hasTag`, `pause` and the rest work as on any
[machine](/guide/machines). Keep the actor's own data, such as health, in its context.

Because a message waits for the next step, an actor that sends a message from a handler never runs the other actor
inside its own move. Two actors can send each other messages back and forth without either one running inside the
other.

::: code-group

```luau [ServerScriptService/Guards.server.luau]
const RunService = game:GetService("RunService")
const GuardStates = require(ReplicatedStorage.GuardStates)

const attacking = Canopy.query():inState("attacking")

const function spawnGuard(model: Model)
	const guard = GuardStates.S.actor(GuardStates.tree, { model = model, health = 100 }, {
		at = os.clock(),
	})

	model:SetAttribute("ActorId", guard:getId())
	model.Destroying:Once(function()
		guard:stop()
	end)

	return guard
end

RunService.Heartbeat:Connect(function()
	Canopy.step(os.clock())

	-- Every guard swinging right now.
	for id, guard in attacking do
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
	options: MachineOptions<Context, Event, Name, Data, Record>?
): Actor<Context, Event, Name, Data, Record, Info>
```

Makes a started actor in the tree's `initial` state, as [`new`](/guide/setup#new) makes a machine, gives it a new id,
and adds it to [`Canopy.step`](#step). `options` are the [machine options](/guide/machines#machineoptions), and the
errors of [`new`](/guide/setup#new) apply, starting with `Canopy.actor:`.

An actor is stepped by `Canopy.step`, so it cannot be added to a [group](/guide/groups).

### getId <Badge type="tip" text="Added in 0.3.0" />

```luau
actor:getId(): number
```

Returns the actor's id. Ids count up from 1 and are never reused, so an old id never finds a newer actor.

### Actor type <Badge type="tip" text="Added in 0.3.0" />

```luau
type Actor<Context, Event, Name, Data, Record = nil, Info = nil> = Machine<Context, Event, Name, Data, Record, Info> & {
	getId: (self) -> number,
}
```

## Messages

### send <Badge type="tip" text="Added in 0.3.0" />

```luau
actor:send(event: Event, data: Data?, at: number?, options: SendOptions?): boolean
S.send(id: number, event: Event, data: Data?, options: SendOptions?): boolean
Canopy.send(id: number, event: any, data: any?, options: SendOptions?): boolean
```

`actor:send` puts the message in the actor's mailbox and returns `false`, because the actor has not moved yet. `at` is
not used: the message is handled at the time of the step that delivers it. `options.buffer` works as on a machine, from
the moment the message is handled.

`S.send` and `Canopy.send` send to the actor with `id`. They return whether there was a running actor with that id, so
a message to a stopped actor is dropped and returns `false`. `S.send` checks `event` against the setup's types.

On each step, the actor first runs its time-ups and `onProcess` as [`process`](/guide/machines#process) does, then
handles its messages in the order they were sent. A message sent while that happens, by the actor itself or by
another actor, waits for the next step.

### process <Badge type="tip" text="Added in 0.3.0" />

```luau
actor:process(now: number): boolean
```

Runs one step of this actor alone: its time-ups, `onProcess` and its messages. Returns whether it moved. Most games step
every actor at once with [`Canopy.step`](#step) instead.

## Stepping and finding actors

### step <Badge type="tip" text="Added in 0.3.0" />

```luau
Canopy.step(now: number): number
```

Steps the actors that poll with `onProcess`, that have messages waiting, or whose next duration ended at or before
`now`. It works like [`group:process`](/guide/groups#process), so an actor that is only waiting costs nothing.
Returns how many moved.

### getActor <Badge type="tip" text="Added in 0.3.0" />

```luau
Canopy.getActor(id: number): Actor?
```

Returns the running actor with `id`, or `nil`.

### getActorCount <Badge type="tip" text="Added in 0.3.0" />

```luau
Canopy.getActorCount(): number
```

Returns how many actors are running.

### query <Badge type="tip" text="Added in 0.3.0" />

```luau
Canopy.query(): ActorQuery
```

Returns a query over every running actor. Narrow it with the methods below. Each returns a new query and leaves the
one it was called on as it was, so build a query once and read it every frame.

Read a query with `for id, actor in query do`, [`getActors`](#getactors) or [`count`](#count). The actors come lowest
id first. They are found before the first one is returned, so you may move or stop them while you read.

```luau
const bossesFighting = Canopy.query()
	:inState("fighting")
	:ofTree(EnemyStates.tree)
	:where(function(actor)
		return actor:getContext().isBoss
	end)

for id, boss in bossesFighting do
	-- ...
end
```

### inState <Badge type="tip" text="Added in 0.3.0" />

```luau
query:inState(name: string): ActorQuery
```

Keeps the actors in the state named `name`, or in a state inside it, as [`isIn`](/guide/machines#isin) reads it.

Canopy keeps an index of the actors in each state a query has named first: it is made when the query is first read,
and from then on actors join it as they enter the state and leave it as they leave. So finding them does not look at
the other actors, and a state no query names costs nothing. Further `inState` calls are checked on each actor the
first one found.

One name stands for that state in every tree. Add [`ofTree`](#oftree) to tell trees apart.

### hasTag <Badge type="tip" text="Added in 0.3.0" />

```luau
query:hasTag(tag: string): ActorQuery
```

Keeps the actors with a state on their active path that has `tag`, as [`hasTag`](/guide/machines#hastag) reads it.

### ofTree <Badge type="tip" text="Added in 0.3.0" />

```luau
query:ofTree(tree: Tree): ActorQuery
```

Keeps the actors made from `tree`.

### where <Badge type="tip" text="Added in 0.3.0" />

```luau
query:where(filter: (actor: Actor) -> boolean): ActorQuery
```

Keeps the actors for which `filter` returns `true`, such as by a field of their context.

### getActors <Badge type="tip" text="Added in 0.3.0" />

```luau
query:getActors(): { Actor }
```

Returns the actors that match, lowest id first, in a new list.

### count <Badge type="tip" text="Added in 0.3.0" />

```luau
query:count(): number
```

Returns how many actors match.

| | Cause | Message |
| --- | --- | --- |
| <Badge type="danger" text="Error" /> | `inState` was given something that is not a string | `Canopy: inState takes a state's name.` |
| <Badge type="danger" text="Error" /> | `hasTag` was given something that is not a string | `Canopy: hasTag takes a tag.` |
| <Badge type="danger" text="Error" /> | `where` was given something that is not a function | `Canopy: where takes a function.` |

## Stopping

[`stop`](/guide/machines#stop) leaves every state, as on a machine, empties the mailbox and takes the actor out of
`Canopy.step`, `getActor` and every query.

### isActor <Badge type="tip" text="Added in 0.3.0" />

```luau
Canopy.isActor(value: unknown): boolean
```

Returns whether `value` was made by `actor`. An actor is a machine too, so `Canopy.isMachine` returns `true` for it.

### isQuery <Badge type="tip" text="Added in 0.3.0" />

```luau
Canopy.isQuery(value: unknown): boolean
```

Returns whether `value` was made by `query`.
