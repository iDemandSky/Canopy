---
title: Groups
description: Process many machines in one call, paying only for the machines that have something to do.
outline: [2, 3]
---

# Groups

A group holds many machines and processes them together. Each [`process`](#process) runs only:

- the machines in a state with `onProcess`, which must run every time, and
- the machines whose next [duration](/guide/states#timed-states) has ended.

A machine that is only waiting, for an event or for a duration that has not ended, costs nothing. The group keeps the
end times in a heap, so finding the machines that are due does not look at the others. With a thousand enemies that
mostly stand still, one `group:process` costs a fraction of calling `process` on each one.

::: code-group

```luau [ServerScriptService/Enemies.server.luau]
const RunService = game:GetService("RunService")
const EnemyStates = require(ReplicatedStorage.EnemyStates)

const enemies = EnemyStates.S.group()

const function spawnEnemy(model: Model)
	const machine = EnemyStates.S.new(EnemyStates.tree, contextOf(model), {
		at = os.clock(),
	})

	enemies:add(machine)
	model.Destroying:Once(function()
		machine:stop()
	end)
end

RunService.Heartbeat:Connect(function()
	enemies:process(os.clock())
end)
```

:::

Sending events and calling `goTo` work as on any machine. The group learns of the new end time each time a machine moves,
is [paused, resumed or slowed](/guide/machines#pausing-and-slowing), or has an end changed by its own functions.

## Making a group

### group <Badge type="tip" text="Added in 0.1.0" />

```luau
S.group(): Group<Context, Event, Name, Data, Record, Info>
```

Makes an empty group for machines of this setup.

## Using a group

### add <Badge type="tip" text="Added in 0.1.0" />

```luau
group:add(machine: Machine<Context, Event, Name, Data, Record, Info>): ()
```

Adds a machine. A machine is in one group at most. Adding it to its own group again, or adding a stopped machine, does
nothing.

| | Cause | Message |
| --- | --- | --- |
| <Badge type="danger" text="Error" /> | `machine` was not made with `new` or `restore` | `Canopy: a group holds machines made with new or restore.` |
| <Badge type="danger" text="Error" /> | `machine` is in another group | `Canopy: the machine is in another group already. Remove it from that group first.` |

### remove <Badge type="tip" text="Added in 0.1.0" />

```luau
group:remove(machine: Machine<Context, Event, Name, Data, Record, Info>): ()
```

Takes a machine out of the group. A machine that is [stopped](/guide/machines#stop) leaves its group by itself.

### process <Badge type="tip" text="Added in 0.1.0" />

```luau
group:process(now: number): number
```

Processes the machines that poll with `onProcess` and those whose next duration ended at or before `now`, as
[`machine:process`](/guide/machines#process) would. Returns how many of them moved.

The machines due are found before any of them runs, so a machine's functions may send events to other machines in the
group, add machines or remove them. A machine made due during the call, such as one entering a state with a duration of
`0`, runs on the next call.

### has <Badge type="tip" text="Added in 0.1.0" />

```luau
group:has(machine: Machine<Context, Event, Name, Data, Record, Info>): boolean
```

Returns whether `machine` is in the group.

### getSize <Badge type="tip" text="Added in 0.1.0" />

```luau
group:getSize(): number
```

Returns how many machines are in the group.

### getMachines <Badge type="tip" text="Added in 0.1.0" />

```luau
group:getMachines(): { Machine<Context, Event, Name, Data, Record, Info> }
```

Returns a new list of the machines in the group, in no particular order.

## Pausing and slowing a group

Freeze a whole wave for a pause menu, or slow every enemy for slow motion, without looping over the machines. The group
keeps its pause and time scale apart from each machine's own:

- A machine is paused while its owner paused it, its group paused it, or both. It runs again once neither does, so a
  group's `resume` does not undo a machine's own [`pause`](/guide/machines#pause).
- A machine's durations run at its own [time scale](/guide/machines#settimescale) times its group's.
  `machine:getTimeScale()` returns its own, and its [snapshot](/guide/machines#snapshots) keeps only its own.
- A machine added to a paused or slowed group joins the pause and the scale at its last process time. A machine removed
  leaves them behind, at its last process time, and keeps its own.

### pause <Badge type="tip" text="Added in 0.3.0" />

```luau
group:pause(
	at: number? -- When to freeze the durations; each machine's last process time by default
): ()
```

Pauses every machine in the group, as [`machine:pause`](/guide/machines#pause) does, and each machine added while the
group stays paused. Pausing a paused group does nothing.

### resume <Badge type="tip" text="Added in 0.3.0" />

```luau
group:resume(
	at: number? -- When to unfreeze the durations; each machine's last process time by default
): ()
```

Resumes the machines the group paused, as [`machine:resume`](/guide/machines#resume) does. A machine its owner paused
as well stays paused until its owner resumes it. Resuming a group that is not paused does nothing.

### isPaused <Badge type="tip" text="Added in 0.3.0" />

```luau
group:isPaused(): boolean
```

Returns whether the group is paused.

### setTimeScale <Badge type="tip" text="Added in 0.3.0" />

```luau
group:setTimeScale(
	scale: number, -- How fast the machines' durations run, times their own scale: 2 is twice as fast
	at: number? -- When the new scale starts; each machine's last process time by default
): ()
```

Multiplies the time scale of every machine in the group, and of each one added later, by `scale` from `at` on. The time
each timed state has left is stretched or shrunk to match, as [`machine:setTimeScale`](/guide/machines#settimescale)
does. `1` takes the group's part away.

| | Cause | Message |
| --- | --- | --- |
| <Badge type="danger" text="Error" /> | `scale` is not more than 0, or is `math.huge` | `Canopy: the time scale must be more than 0.` |

### getTimeScale <Badge type="tip" text="Added in 0.3.0" />

```luau
group:getTimeScale(): number
```

Returns the group's time scale, `1` unless changed.

### isGroup <Badge type="tip" text="Added in 0.1.0" />

```luau
Canopy.isGroup(value: unknown): boolean
```

Returns whether `value` was made by `group`.
