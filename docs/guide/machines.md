---
title: Machines
description: Send events to a machine, process it with the time, move it directly, and watch it with hooks.
outline: [2, 3]
---

# Machines

A machine is made from a tree with [`S.new`](/guide/setup#new). It keeps the states it is in and one
[run](/types/states#run) for each, and it reads no clock: every call that moves it uses the time you pass, or the time
of the last `process`.

The examples on this page use a machine like this:

::: code-group

```luau [ServerScriptService/Enemies.server.luau]
const ReplicatedStorage = game:GetService("ReplicatedStorage")

const EnemyStates = require(ReplicatedStorage.EnemyStates)

const S = EnemyStates.S

const machine = S.new(EnemyStates.tree, {
	model = workspace.Goblin,
	target = nil,
}, {
	at = os.clock(),
})
```

:::

## How a machine moves

A machine is always in a path of states, from an outermost state down to an innermost one. A move to a target:

1. finds the part of the current path that the target's path shares,
2. leaves every state below it, innermost first,
3. enters every state down to the target, then the target's `initial` child and its `initial` child, until a state
   with no children.

A target that is already in the path is left and entered again, with a new run. A target the tree does not have
leaves the machine where it is, with one warning per tree and name.

## Moving the machine

### send <Badge type="tip" text="Added in 0.1.0" />

```luau
machine:send(
	event: Event, -- The event's name
	data: Data?, -- Passed to a handler function, and to the states entered
	at: number?, -- The time of the event; the last process time by default
	options: SendOptions? -- { buffer: number? }, to keep an event no state takes
): boolean
```

Sends an event to the innermost state, then outwards until a state's [handler](/guide/states#handlers) takes it.
Returns whether the machine moved. Called while the machine is moving, the event waits until the move has finished,
and `send` returns `false`.

With `options.buffer`, an event no state takes is kept for that many seconds and tried again. See
[Buffering input](#buffering-input).

| | Cause | Message |
| --- | --- | --- |
| <Badge type="danger" text="Error" /> | `options.buffer` is not a number of 0 or more | `Canopy: 'buffer' must be seconds, 0 or more.` |

### Buffering input

A player who presses attack a moment before the current attack ends expects the next one to come out. Send the input with
a `buffer`, and an event no state takes, or one whose move a [cooldown](/guide/states#cooldowns) or
[`canEnter`](/guide/states#entry-conditions) refuses, is kept and tried again:

- after each move made by `send` or `goTo`, and
- on each [`process`](#process), including in a [group](/guide/groups),

until a state takes it, or `buffer` seconds after it was sent. The time is real time: pausing or slowing the machine does
not stretch it.

::: code-group

```luau [StarterPlayerScripts/Input.client.luau]
UserInputService.InputBegan:Connect(function(input, isProcessed)
	if not isProcessed and input.UserInputType == Enum.UserInputType.MouseButton1 then
		machine:send("attack", nil, os.clock(), {
			buffer = 0.25,
		})
	end
end)
```

:::

One copy of each event is kept: sending it again with a buffer replaces the kept one, with the new data and expiry. A
retry is [traced](#tracing) only when a state takes it. The buffer is left out of [snapshots](#snapshots), and
[`stop`](#stop) clears it.

### isBuffered <Badge type="tip" text="Added in 0.1.0" />

```luau
machine:isBuffered(event: Event): boolean
```

Returns whether `event` is kept, waiting to be tried again.

### clearBuffer <Badge type="tip" text="Added in 0.1.0" />

```luau
machine:clearBuffer(event: Event?): ()
```

Drops `event` from the buffer, or every kept event when `event` is `nil`. Use it when an input should no longer count,
such as when the player lets go of a held button.

### process <Badge type="tip" text="Added in 0.1.0" />

```luau
machine:process(now: number): boolean
```

Advances the machine to `now`:

1. Each state whose `run.endsAt` has passed runs its time-up, from that state outwards, once per stay.
2. Each state's `onProcess` runs, outermost first. The first one to return a `goTo` moves the machine.
3. After a move, it starts again from step 1, until nothing moves or it has made `maxMoves` moves.

Returns whether the machine moved. A machine that is moving or stopped returns `false` at once.

- `now: number` — the current time, in the same clock as `options.at`, such as `os.clock()`.

| | Cause | Message |
| --- | --- | --- |
| <Badge type="warning" text="Warning" /> | `maxMoves` moves were made in one call | `Canopy: stopped after <moves> moves in one process, at '<path>'.` |
| <Badge type="warning" text="Warning" /> | `onProcess` returned something that is not a `goTo` or `stay` | `Canopy: '<name>' returned something that is not a goTo or stay from onProcess.` |
| <Badge type="warning" text="Warning" /> | A handler function returned something that is not a `goTo` or `stay` | `Canopy: a handler of '<name>' returned something that is not a goTo or stay.` |

### goTo <Badge type="tip" text="Added in 0.1.0" />

```luau
machine:goTo(
	target: Name, -- The state to move to
	data: Data?, -- Reaches every state entered, as run.data
	at: number? -- The time of the move; the last process time by default
): boolean
```

Moves the machine to `target` at once, as a returned `goTo` would. Returns `false` when the tree has no state named
`target`, or when a state it would enter is [cooling down](/guide/states#cooldowns) or
[refuses the move](/guide/states#entry-conditions). Called while the machine is moving, the move waits until the current one has finished, and `goTo` returns
whether the tree has `target`.

| | Cause | Message |
| --- | --- | --- |
| <Badge type="warning" text="Warning" /> | The tree has no state named `target` (once per tree and name) | `Canopy: '<target>' is not in the tree, so the machine stays where it is.` |

### resetCooldown <Badge type="tip" text="Added in 0.1.0" />

```luau
machine:resetCooldown(name: Name?): ()
```

Ends the [cooldown](/guide/states#cooldowns) of `name`, or of every state when `name` is `nil`, so it can be entered at
once.

### forget <Badge type="tip" text="Added in 0.1.0" />

```luau
machine:forget(name: Name?): ()
```

Clears the child that `name` [remembers](/guide/states#remembering-a-child), or what every state remembers when `name`
is `nil`, so the state enters its `initial` child again.

### stop <Badge type="tip" text="Added in 0.1.0" />

```luau
machine:stop(): ()
```

Leaves every state, innermost first, running `onEnd` and `onExit` for each, and stops the machine for good. A stopped
machine ignores `send`, `goTo` and `process`. Call it when the owner is removed.

## Pausing and slowing

Hitstop, stuns and slow motion change how fast a machine's [timed states](/guide/states#timed-states) run, without
changing the clock passed to `process`. `run.startedAt` and `run.endsAt` stay in that clock: pausing or scaling moves
`run.endsAt` so that the time each state has left is kept, or stretched.

Only durations are affected. [Cooldowns](/guide/states#cooldowns) and the times recorded in the
[history](/guide/history) run in real time.

### pause <Badge type="tip" text="Added in 0.1.0" />

```luau
machine:pause(at: number?): ()
```

Freezes every duration at `at`, the last process time by default. While paused, [`process`](#process) does nothing: no
time-ups and no `onProcess`. Events and `goTo` still move the machine, and a state entered while paused starts its
duration when the machine resumes. Pausing a paused machine does nothing.

### resume <Badge type="tip" text="Added in 0.1.0" /> <Badge type="warning" text="Changed in 0.3.0" />

```luau
machine:resume(at: number?): ()
```

Unfreezes the durations at `at`, pushing the end of each back by the time it spent paused. An end that had already
passed before the pause stays where it is, so the next `process` runs its time-up.

Changed in 0.3.0: a machine its [group paused](/guide/groups#pause) stays paused until the group resumes too.

### isPaused <Badge type="tip" text="Added in 0.1.0" /> <Badge type="warning" text="Changed in 0.3.0" />

```luau
machine:isPaused(): boolean
```

Returns whether the durations are frozen: [`pause`](#pause) was called without a [`resume`](#resume) since, or the
machine's [group is paused](/guide/groups#pause).

Changed in 0.3.0: also `true` while the group pauses the machine.

### setTimeScale <Badge type="tip" text="Added in 0.1.0" /> <Badge type="warning" text="Changed in 0.3.0" />

```luau
machine:setTimeScale(scale: number, at: number?): ()
```

Changes how fast durations run from `at` on. `2` makes them run twice as fast and `0.5` half as fast. The time each
timed state has left is stretched or shrunk to match, and every duration rolled after is divided by `scale`. Set it on
a paused machine to change the time left that `resume` will start from.

Changed in 0.3.0: in a group with its own [time scale](/guide/groups#settimescale), durations run at `scale` times the
group's.

| | Cause | Message |
| --- | --- | --- |
| <Badge type="danger" text="Error" /> | `scale` is not more than 0, or is `math.huge` | `Canopy: the time scale must be more than 0.` |

### getTimeScale <Badge type="tip" text="Added in 0.1.0" />

```luau
machine:getTimeScale(): number
```

Returns the machine's own time scale, `1` unless changed, without its group's.

## Reading the machine

### isIn <Badge type="tip" text="Added in 0.1.0" />

```luau
machine:isIn(name: Name): boolean
```

Returns whether the machine is in `name`, or in a state inside it.

### hasTag <Badge type="tip" text="Added in 0.1.0" />

```luau
machine:hasTag(tag: string): boolean
```

Returns whether a state on the active path has `tag` in its [`tags`](/guide/states#tags). A stopped machine has no tags.

| | Cause | Message |
| --- | --- | --- |
| <Badge type="warning" text="Warning" /> | `tag` is not in the setup's `tags` (once per tree and tag) | `Canopy: '<tag>' is not one of the tags given to setup.` |

### getTags <Badge type="tip" text="Added in 0.1.0" />

```luau
machine:getTags(): { string }
```

Returns the tags of every state on the active path, sorted, in a new list.

### getInfo <Badge type="tip" text="Added in 0.2.0" />

```luau
machine:getInfo(): Info?
```

Returns the [`info`](/guide/states#info) of the innermost state the machine is in, or of the nearest state holding it
that has one. `nil` when none of them has `info`, or when the machine has stopped. The value is shared by every machine
of the tree, so do not change it.

### canSend <Badge type="tip" text="Added in 0.1.0" />

```luau
machine:canSend(
	event: Event,
	data: Data?, -- What the event would carry, passed to each canEnter
	at: number? -- The time to check cooldowns at; the last process time by default
): boolean
```

Returns whether a state the machine is in has a handler for `event`, without sending it. Use it to grey out a button,
or to keep an input buffered until the machine can take it. A handler function counts, even though it may return `nil`
and pass the event on, because finding out would mean calling it. A handler naming a state that a move would not enter,
because it is [cooling down](/guide/states#cooldowns) at `at` or its [`canEnter`](/guide/states#entry-conditions)
refuses `data`, does not count. A stopped machine returns `false`.

`canSend` runs each `canEnter` on the way, so keep them free of side effects.



### getPath <Badge type="tip" text="Added in 0.1.0" />

```luau
machine:getPath(): { Name }
```

Returns a copy of the names of the states the machine is in, outermost first.

### getLeaf <Badge type="tip" text="Added in 0.1.0" />

```luau
machine:getLeaf(): Name?
```

Returns the innermost state the machine is in, or `nil` once it has stopped.

### getRun <Badge type="tip" text="Added in 0.1.0" />

```luau
machine:getRun(name: Name): RunInfo<Name, Data>?
```

Returns the [run](/types/states#runinfo) of `name` while the machine is in it, or `nil`. A state's memory is its own,
so it is not included.

### isCoolingDown <Badge type="tip" text="Added in 0.1.0" />

```luau
machine:isCoolingDown(name: Name, at: number?): boolean
```

Returns whether `name` was left less than its [`cooldown`](/guide/states#cooldowns) ago, at `at` or the last process
time.

### getCooldownEnd <Badge type="tip" text="Added in 0.1.0" />

```luau
machine:getCooldownEnd(name: Name): number?
```

Returns when `name` could be entered again after it was last left, even when that time has passed. Returns `nil` for a
state with no cooldown, one never left, one the machine is in, or one whose cooldown was reset.

### isStopped <Badge type="tip" text="Added in 0.1.0" />

```luau
machine:isStopped(): boolean
```

Returns whether [`stop`](#stop) has been called.

### getContext <Badge type="tip" text="Added in 0.1.0" />

```luau
machine:getContext(): Context
```

Returns the context the machine was made with.

### getTree <Badge type="tip" text="Added in 0.1.0" />

```luau
machine:getTree(): Tree<Context, Event, Name, Data, Record, Info>
```

Returns the [tree](/guide/trees) the machine was made from.

### getHistory <Badge type="tip" text="Added in 0.1.0" />

```luau
machine:getHistory(): History<Name, Record>?
```

Returns the [history](/guide/history) given in its options, or `nil`.

## Listening <Badge type="tip" text="Added in 0.3.0" />

[Hooks](/types/machines#hooks) are given when the machine is made. To listen later, such as from a UI that mounts after
the machine exists, connect a listener. Each takes the same arguments as the hook of the same name, runs after it, and
returns a function that disconnects it. Disconnecting twice does nothing.

```luau
local disconnect = machine:onChanged(function(context, path, previousPath, at)
	label.Text = table.concat(path, " > ")
end)

-- When the UI unmounts:
disconnect()
```

Listeners run in the order they were connected. One disconnected while the others are being called is not called. A
machine with no listeners left calls only its hooks again, so listening costs nothing once everything has disconnected.

### onEnter <Badge type="tip" text="Added in 0.3.0" />

```luau
machine:onEnter(
	listener: (context: Context, name: Name, run: RunInfo<Name, Data>) -> () -- Called as each state is entered
): () -> () -- Disconnects the listener
```

Calls `listener` as each state is entered, after its `onStart` and the [`onEnter`](/types/machines#hooks) hook.

- `listener` — called with:
  - `context: Context` — the machine's context.
  - `name: Name` — the state entered.
  - `run: RunInfo<Name, Data>` — the state's [run](/types/states#runinfo).

Returns a function that disconnects `listener`.

| | Cause | Message |
| --- | --- | --- |
| <Badge type="danger" text="Error" /> | `listener` is not a function | `Canopy: onEnter takes a function.` |

### onExit <Badge type="tip" text="Added in 0.3.0" />

```luau
machine:onExit(
	listener: (context: Context, name: Name, run: RunInfo<Name, Data>) -> () -- Called as each state is left
): () -> () -- Disconnects the listener
```

Calls `listener` as each state is left, after its `onEnd` and the [`onExit`](/types/machines#hooks) hook.

- `listener` — called with:
  - `context: Context` — the machine's context.
  - `name: Name` — the state left.
  - `run: RunInfo<Name, Data>` — the state's [run](/types/states#runinfo).

Returns a function that disconnects `listener`.

| | Cause | Message |
| --- | --- | --- |
| <Badge type="danger" text="Error" /> | `listener` is not a function | `Canopy: onExit takes a function.` |

### onChanged <Badge type="tip" text="Added in 0.3.0" />

```luau
machine:onChanged(
	listener: (context: Context, path: { Name }, previousPath: { Name }, at: number) -> () -- Called after each move
): () -> () -- Disconnects the listener
```

Calls `listener` once after each move, after the [`onChanged`](/types/machines#hooks) hook.

- `listener` — called with:
  - `context: Context` — the machine's context.
  - `path: { Name }` — the states it is in now, outermost first.
  - `previousPath: { Name }` — the states it was in before the move.
  - `at: number` — the time of the move.

Both paths are copies made once per move and shared by the hook and every listener, so do not change them.

Returns a function that disconnects `listener`.

| | Cause | Message |
| --- | --- | --- |
| <Badge type="danger" text="Error" /> | `listener` is not a function | `Canopy: onChanged takes a function.` |

### onEvent <Badge type="tip" text="Added in 0.3.0" />

```luau
machine:onEvent(
	listener: (context: Context, entry: TraceEntry<Event, Name, Data>) -> () -- Called after each event and time-up
): () -> () -- Disconnects the listener
```

Calls `listener` after each event and time-up, after the [`onEvent`](/types/machines#hooks) hook, whether or not the
machine keeps a [trace](#tracing).

- `listener` — called with:
  - `context: Context` — the machine's context.
  - `entry: TraceEntry<Event, Name, Data>` — a copy of what happened, as a [`TraceEntry`](/types/machines#traceentry).

Returns a function that disconnects `listener`.

| | Cause | Message |
| --- | --- | --- |
| <Badge type="danger" text="Error" /> | `listener` is not a function | `Canopy: onEvent takes a function.` |

## Tracing

When a machine does not do what you expect, the trace says why: each event and time-up, the state whose handler took it,
and whether the machine moved. An event no state handles shows up with `handledBy = nil`. Keep the last entries with
`options.trace`, or get each one as it happens with the [`onEvent`](/types/machines#hooks) hook. A machine with neither does no work
for it.

::: code-group

```luau [ServerScriptService/Debug.server.luau]
const machine = S.new(CharacterStates.tree, context, {
	trace = 32,
})

-- Later, when something looks wrong:
for _, entry in machine:getTrace(10) do
	print(entry.at, entry.event or "time up", entry.handledBy or "ignored", entry.hasMoved)
end
```

:::

### getTrace <Badge type="tip" text="Added in 0.1.0" />

```luau
machine:getTrace(count: number?): { TraceEntry<Event, Name, Data> }
```

Returns copies of the last `count` entries, or all of those kept, oldest first. Empty unless `options.trace` was given. Each entry is a
[`TraceEntry`](/types/machines#traceentry).

### describe <Badge type="tip" text="Added in 0.3.0" />

```luau
machine:describe(
	now: number? -- The time to measure what is left from; the last process time by default
): string -- The machine as text, one line per fact
```

Returns the machine as readable text, to `print` while debugging or to show in a `TextLabel` above an NPC. It lists:

- the path and the time it was described at,
- each state it is in, indented by depth, with when it was entered, its data, its time left and its next cue,
- its tags, if any,
- the pause and who holds it (`own`, `group` or both), and the time scale, when either is set,
- the cooldowns still running and the buffered events,
- the last 5 entries of the [trace](#tracing), when one is kept.

A stopped machine is described as `stopped`. While paused, the time left is the time left when the pause began. The text
is for people: its layout may change between versions, so do not parse it.

```text
combo > first at 1.25
  combo: entered 1.00, data "heavy"
    first: entered 1.00, data "heavy", 1.75s left, next cue in 0.25s
trace, last 1 of 1:
  1.00  attack: handled by idle, moved
```

| | Cause | Message |
| --- | --- | --- |
| <Badge type="danger" text="Error" /> | `now` is given and is not a number | `Canopy: describe takes a time in seconds.` |

## Snapshots


A snapshot is where a machine stands, as plain data: tables, strings, numbers and booleans. Send it through a
`RemoteEvent` so a client can show the server's state, or save it and [restore](/guide/setup#restore) it later. It holds
every run's name, data and times, and the machine's time, pause, time scale, cooldowns and remembered children. It does
not hold the states' [memory](/guide/states#memory), which `restore` makes again, or the
[history](/guide/history#history), which you keep yourself.

`data` is copied by reference, so keep it to values a `RemoteEvent` can carry when the snapshot is sent.

::: code-group

```luau [ServerScriptService/Enemies.server.luau]
machine:send("spotted", nil, os.clock())
remote:FireAllClients(enemyId, machine:getSnapshot())
```

```luau [StarterPlayerScripts/Enemies.client.luau]
remote.OnClientEvent:Connect(function(enemyId, snapshot)
	machines[enemyId] = S.restore(EnemyStates.tree, contextOf(enemyId), snapshot)
end)
```

:::

### getSnapshot <Badge type="tip" text="Added in 0.1.0" />

```luau
machine:getSnapshot(): Snapshot<Name, Data>
```

Returns where the machine stands. Each call makes new tables, so changing a snapshot does not change the machine. Its
fields are listed under [`Snapshot`](/types/machines#snapshot).

To send many machines often, pack each snapshot into a `buffer` with
[`tree:encodeSnapshot`](/guide/trees#encodesnapshot), and read it back on the client with
[`tree:decodeSnapshot`](/guide/trees#decodesnapshot):

::: code-group

```luau [ServerScriptService/Enemies.server.luau]
remote:FireAllClients(enemyId, EnemyStates.tree:encodeSnapshot(machine:getSnapshot()))
```

```luau [StarterPlayerScripts/Enemies.client.luau]
remote.OnClientEvent:Connect(function(enemyId, packed)
	local snapshot = EnemyStates.tree:decodeSnapshot(packed)

	machines[enemyId] = S.restore(EnemyStates.tree, contextOf(enemyId), snapshot)
end)
```

:::

## Options

`S.new` and `S.restore` take [`MachineOptions`](/types/machines#machineoptions): the start time,
[hooks](/types/machines#hooks), a seeded `Random`, the move limit, a [history](/guide/history), the time scale and the
[trace](#tracing) length. Their types are on the [Machines types](/types/machines) page.
