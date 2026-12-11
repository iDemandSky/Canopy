---
title: Machine types
description: The types of machine options, hooks, snapshots, traces and actors.
outline: [2, 3]
---

# Machine types

These are the types a [machine](/guide/machines) takes and gives back. The machine's own methods are listed on the
[Machines](/guide/machines) page.

## MachineOptions <Badge type="tip" text="Added in 0.1.0" />

```luau
type MachineOptions<Context, Event, Name, Data, Record = nil> = {
	at: number?,
	hooks: Hooks<Context, Event, Name, Data>?,
	random: Random?,
	maxMoves: number?,
	history: History<Name, Record>?,
	timeScale: number?,
	trace: number?,
}
```

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `at` | `number?` | `0` | The start time. Pass the clock you will pass to `process`. |
| `hooks` | [`Hooks`](#hooks)`?` | `{}` | Functions told about each move. |
| `random` | `Random?` | `math.random` | Rolls `{ min, max }` durations. Pass a seeded `Random` for repeatable runs. |
| `maxMoves` | `number?` | `16` | How many moves one `process` may make, so states that send each other back and forth cannot hang. |
| `history` | [`History`](/guide/history)`?` | `nil` | Where the entries of recorded states go. Without one, nothing is recorded. |
| `timeScale` | `number?` | `1` | How fast durations run. See [Pausing and slowing](/guide/machines#pausing-and-slowing). |
| `trace` | `number?` | `nil` | How many events and time-ups to keep for [`getTrace`](/guide/machines#gettrace). None by default. |

## Hooks <Badge type="tip" text="Added in 0.1.0" />

```luau
type Hooks<Context, Event, Name, Data> = {
	onEnter: ((context: Context, name: Name, run: RunInfo<Name, Data>) -> ())?,
	onExit: ((context: Context, name: Name, run: RunInfo<Name, Data>) -> ())?,
	onChanged: ((context: Context, path: { Name }, previousPath: { Name }, at: number) -> ())?,
	onEvent: ((context: Context, entry: TraceEntry<Event, Name, Data>) -> ())?,
}
```

Hooks tell the owner what the machine does, without adding code to every state. Use them to play animations, replicate
the state, or log.

- `onEnter` — after a state's `onStart`, with the state's name and run.
- `onExit` — after a state's `onEnd`, with the state's name and run.
- `onChanged` — once after each move, with copies of the new and the previous path, and the time of the move.
- `onEvent` — after each event and time-up, with a copy of its [trace entry](#traceentry): which state handled it, if
  any, and whether the machine moved.

## SendOptions <Badge type="tip" text="Added in 0.1.0" />

```luau
type SendOptions = {
	buffer: number?,
}
```

How [`send`](/guide/machines#send) treats an event no state takes.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `buffer` | `number?` | `nil` | Seconds to keep the event and try it again, after each move and on each `process`, until a state takes it. See [Buffering input](/guide/machines#buffering-input). |

## Snapshot <Badge type="tip" text="Added in 0.1.0" />

```luau
type Snapshot<Name, Data> = {
	runs: { SnapshotRun<Name, Data> },
	time: number,
	pausedAt: number?,
	timeScale: number?,
	cooldownEnds: { [Name]: number }?,
	remembered: { [Name]: Name }?,
}

type SnapshotRun<Name, Data> = {
	name: Name,
	data: Data?,
	startedAt: number,
	endsAt: number?,
	isTimeUp: boolean,
	cue: number?,
	cueAt: number?,
}
```

| Field | Description |
| --- | --- |
| `runs` | The runs of the states the machine is in, outermost first. A run's `endsAt` is `nil` for a state with no duration, because `math.huge` cannot be saved as JSON. A run's `cue` and `cueAt` are the next cue of its [timeline](/guide/states#timelines) and when it runs, `nil` once every cue has run. |
| `time` | The last process time. |
| `pausedAt` | When the machine was [paused](/guide/machines#pause), `nil` while running. |
| `timeScale` | The [time scale](/guide/machines#settimescale), `nil` for 1. |
| `cooldownEnds` | When each state left with a [cooldown](/guide/states#cooldowns) can be entered again. |
| `remembered` | The child each [`remember`](/guide/states#remembering-a-child) state was last in. |

## TraceEntry <Badge type="tip" text="Added in 0.1.0" />

```luau
type TraceEntry<Event, Name, Data> = {
	event: Event?,
	isTimeUp: boolean,
	data: Data?,
	at: number,
	handledBy: Name?,
	hasMoved: boolean,
}
```

| Field | Description |
| --- | --- |
| `event` | The event sent, `nil` for a time-up. |
| `isTimeUp` | Whether this was the end of a duration rather than an event. |
| `data` | The event's data. |
| `at` | The time of the event, or the end of the duration for a time-up. |
| `handledBy` | The state whose handler took it, `nil` when no state did. |
| `hasMoved` | Whether the machine moved. |

## Actor <Badge type="tip" text="Added in 0.3.0" />

```luau
type Actor<Context, Event, Name, Data, Record = nil, Info = nil> = Machine<Context, Event, Name, Data, Record, Info> & {
	getId: (self) -> number,
}
```

A [machine](/guide/machines) with an id and a mailbox, made with [`S.actor`](/guide/actors#actor). Its methods are listed on
the [Actors](/guide/actors) page.

## ActorQuery <Badge type="tip" text="Added in 0.3.0" />

The running actors that match some conditions, made with [`Canopy.query`](/guide/actors#query). Each narrowing returns
a new query. Its methods are listed under [`query`](/guide/actors#query).
