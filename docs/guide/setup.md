---
title: Setup
description: Name a machine's types once with setup, then build its states, tree, goTos and machines.
outline: [2, 3]
---

# Setup

`setup` returns the builders for one kind of machine. Give it the machine's types between `<<` and `>>`, and every
state, tree, goTo and machine built from it is checked against them.

The examples on this page start like this:

::: code-group

```luau [ReplicatedStorage/EnemyStates.luau]
const SuperState = require("@SuperState")

type Context = { model: Model, target: Model? }
type Event = "spotted" | "lost" | "hit"
type Name = "idle" | "fighting" | "chasing" | "attacking" | "stunned"

const S = SuperState.setup<<Context, Event, Name, Model, nil>>()
```

:::

## setup <Badge type="tip" text="Added in 0.1.0" />

```luau
SuperState.setup<<Context, Event, Name, Data, Record>>(
	options: SetupOptions<Event>? -- Every event and tag, to check the keys of each `on` table and each state's tags
): Setup<Context, Event, Name, Data, Record>
```

Returns the builders below, typed with the five types. Give all five, with `nil` for `Data` or `Record` when you don't
use them: a type left out is not checked.

- `options` — a table with:
  - `events: { Event }` — every event the machine can be sent. The type checker checks this list against `Event`,
    but not the keys of an `on` table (see [the known gap](/guide/typing#what-the-analyzer-reports)). With the list,
    [`state`](#state) errors on an `on` key that is not in it, as soon as the state is built, and `send` warns once
    about an event that is not in it and that no state handled.
  - `tags: { string }?` — every [tag](/guide/states#tags) a state may have. With the list, `state` errors on a tag
    that is not in it, and [`hasTag`](/guide/machines#hastag) warns once about a tag that is not in it.

::: code-group

```luau [ReplicatedStorage/CharacterStates.luau]
const S = SuperState.setup<<Context, Event, Name, Data, nil>>({
	events = {
		"knockedBack",
		"landed",
		"moveStarted",
	},
	tags = {
		"canAttack",
		"canMove",
	},
})
```

:::

| | Cause | Message |
| --- | --- | --- |
| <Badge type="danger" text="Error" /> | `options.events` holds something that is not a string | `SuperState.setup: 'events' must be a list of the events' names.` |
| <Badge type="danger" text="Error" /> | `options.tags` holds something that is not a string | `SuperState.setup: 'tags' must be a list of the tags' names.` |
| <Badge type="danger" text="Error" /> | A state's `on` has a key not in `options.events` (from `state` and `withMemory`) | `SuperState.state: '<event>' is not one of the events given to setup.` |
| <Badge type="warning" text="Warning" /> | `send` was given an event not in `options.events` that no state handled (once per tree and event) | `SuperState: '<event>' is not one of the events given to setup.` |

### Setup type <Badge type="tip" text="Added in 0.1.0" />

```luau
type Setup<Context, Event, Name, Data, Record = nil> = {
	state: (definition: StateDefinition<Context, Event, Name, Data, nil, Record>) -> State<Context, Event, Name, Data, Record>,
	withMemory: <Memory>(factory: (context: Context, data: Data?) -> Memory) -> MemoryBuilder<Context, Event, Name, Data, Memory, Record>,
	tree: (definition: TreeDefinition<Context, Event, Name, Data, Record>) -> Tree<Context, Event, Name, Data, Record>,
	goTo: (target: Name, data: Data?) -> GoTo<Name, Data>,
	stay: () -> Stay,
	new: (tree: Tree<Context, Event, Name, Data, Record>, context: Context, options: MachineOptions<Context, Event, Name, Data, Record>?) -> Machine<Context, Event, Name, Data, Record>,
	restore: (tree: Tree<Context, Event, Name, Data, Record>, context: Context, snapshot: Snapshot<Name, Data>, options: MachineOptions<Context, Event, Name, Data, Record>?) -> Machine<Context, Event, Name, Data, Record>,
	group: () -> Group<Context, Event, Name, Data, Record>,
	parallel: (regions: { [string]: Tree<Context, Event, Name, Data, Record> }, context: Context, options: MachineOptions<Context, Event, Name, Data, Record>?) -> Parallel<Context, Event, Name, Data, Record>,
	history: (options: HistoryOptions<Name, Record>?) -> History<Name, Record>,
}
```

- `Context` — the data shared by the whole machine, passed to every state function.
- `Event` — the names of the events the machine can be sent, usually a union of strings.
- `Name` — the names of the states, a union of strings. Each name is used once in the whole tree.
- `Data` — what events and goTos carry, such as a skill's name or a target. `nil` when they carry nothing.
- `Record` — what a recorded state adds to the [history](/guide/history). `nil` when nothing is recorded.

[`history`](/guide/history#history) is listed on the History page, [`group`](/guide/groups#group) on the Groups
page, and [`parallel`](/guide/parallel#parallel) on the Parallel regions page.


## state <Badge type="tip" text="Added in 0.1.0" />

```luau
S.state(definition: StateDefinition<Context, Event, Name, Data, nil, Record>): State<Context, Event, Name, Data, Record>
```

Checks a state with no memory and freezes it. The fields of `definition` are listed on the
[States](/guide/states#state-definition) page.

- `definition: StateDefinition` — the state's children, duration, handlers and functions.

Returns the checked [`State`](/guide/typing#state).

| | Cause | Message |
| --- | --- | --- |
| <Badge type="danger" text="Error" /> | `definition` is not a table | `SuperState.state: a state is a table.` |
| <Badge type="danger" text="Error" /> | `states`, `on`, `onStart`, `onProcess`, `onEnd` or `record` has the wrong type | `SuperState.state: '<field>' must be a <type>.` |
| <Badge type="danger" text="Error" /> | `initial` is not a string | `SuperState.state: 'initial' must be a state's name.` |
| <Badge type="danger" text="Error" /> | `duration` is negative, or a `{ min, max }` with `min > max` | `SuperState.state: 'duration' must be seconds (0 or more) or { min, max }.` |
| <Badge type="danger" text="Error" /> | `onTimeUp` is not a name or a function | `SuperState.state: 'onTimeUp' must be a state's name or a function.` |
| <Badge type="danger" text="Error" /> | `definition` sets `identifier`, `memory` or `cues` | `SuperState.state: 'identifier', 'memory' and 'cues' are set by SuperState. Use withMemory for a state's memory.` |
| <Badge type="danger" text="Error" /> | An entry of `on` is not a name mapped to a name or a function | `SuperState.state: 'on' maps an event's name to a state's name or a function.` |
| <Badge type="danger" text="Error" /> | A child in `states` was not made with `state` | `SuperState.state: 'states' maps names to states made with state.` |

## withMemory <Badge type="tip" text="Added in 0.1.0" />

```luau
S.withMemory<Memory>(
	factory: (context: Context, data: Data?) -> Memory -- Makes the state's memory on each entry
): MemoryBuilder<Context, Event, Name, Data, Memory, Record>
```

Gives the next state data of its own. `factory` runs each time the state is entered, before `onStart`, and what it
returns becomes `run.memory` until the state is left. The memory type is inferred from what `factory` returns, so
`run.memory` is typed inside that state's own functions.

- `factory` — called with:
  - `context: Context` — the machine's context.
  - `data: Data?` — the data of the `goTo` or event that entered the state.

  It returns the memory, of any type.

Returns a [`MemoryBuilder`](#memorybuilder), whose `state` method builds the state.

| | Cause | Message |
| --- | --- | --- |
| <Badge type="danger" text="Error" /> | `factory` is not a function | `SuperState.withMemory: the memory factory must be a function.` |

::: code-group

```luau [ReplicatedStorage/EnemyStates.luau]
const attacking = S.withMemory(function(context, data)
	return {
		swings = 0,
	}
end):state({
	onProcess = function(context, run, now)
		run.memory.swings += 1

		return if run.memory.swings >= 3 then S.goTo("chasing") else nil
	end,
})
```

:::

### MemoryBuilder <Badge type="tip" text="Added in 0.1.0" />

```luau
MemoryBuilder:state(definition: StateDefinition<Context, Event, Name, Data, Memory, Record>): State<Context, Event, Name, Data, Record>
```

Checks and freezes the state, as [`state`](#state) does, with the memory factory attached. Every function of
`definition` gets a `run` whose `memory` has the type the factory returns. It raises the same errors as
[`state`](#state).

## tree <Badge type="tip" text="Added in 0.1.0" />

```luau
S.tree(definition: TreeDefinition<Context, Event, Name, Data, Record>): Tree<Context, Event, Name, Data, Record>
```

Checks the whole tree, indexes every state by name, and freezes it. Build it once and share it between every machine.

- `definition` — a table with:
  - `initial: Name` — the outermost state a machine starts in.
  - `states: { [Name]: State }` — the outermost states, made with [`state`](#state) or [`withMemory`](#withmemory).

Returns the checked [`Tree`](/guide/trees).

| | Cause | Message |
| --- | --- | --- |
| <Badge type="danger" text="Error" /> | `definition` is not a table with a `states` table | `SuperState.tree: a tree is { initial, states }.` |
| <Badge type="danger" text="Error" /> | An outermost state was not made with `state` | `SuperState.tree: 'states' maps names to states made with state.` |
| <Badge type="danger" text="Error" /> | A name is used twice anywhere in the tree | `SuperState.tree: the state '<name>' is used twice. A name must be used once in the whole tree.` |
| <Badge type="danger" text="Error" /> | `initial` is not one of the outermost states | `SuperState.tree: 'initial' must be one of the outermost states.` |
| <Badge type="danger" text="Error" /> | A state with children has no `initial`, or one that is not a child | `SuperState.tree: the state '<name>' holds other states and needs an 'initial' that is one of them.` |
| <Badge type="danger" text="Error" /> | A state has an `initial` but no children | `SuperState.tree: the state '<name>' has an 'initial' but holds no states.` |
| <Badge type="danger" text="Error" /> | A handler in `on` or `onTimeUp` names a state the tree does not have | `SuperState.tree: the state '<name>' goes to '<target>' on <event>, which is not in the tree.` |

## goTo <Badge type="tip" text="Added in 0.1.0" />

```luau
S.goTo(
	target: Name, -- The state to move to
	data: Data? -- Reaches every state entered, as run.data
): GoTo<Name, Data>
```

Makes a [`GoTo`](/guide/typing#goto), the value that `onProcess` and handler functions return to move the machine.
Return [`stay`](#stay) to take an event without moving, or `nil` to pass it on to the outer states.

| | Cause | Message |
| --- | --- | --- |
| <Badge type="danger" text="Error" /> | `target` is not a string | `SuperState.goTo: the target is a state's name.` |

## stay <Badge type="tip" text="Added in 0.1.0" />

```luau
S.stay(): Stay
```

Makes a `Stay`, which a handler function returns to take an event, or a time-up, without moving. The event stops at
that state: the outer states never see it, as when a handler returns a `goTo`. Returning `nil` instead passes it on.

From `onProcess`, `stay` does the same as `nil`: the machine does not move, and the next state's `onProcess` runs.

```luau
on = {
	-- Blocking takes the hit, so the outer `fighting` state does not flinch.
	hit = function(context, run, attacker)
		context.blockedHits += 1

		return S.stay()
	end,
},
```

## new <Badge type="tip" text="Added in 0.1.0" />

```luau
S.new(
	tree: Tree<Context, Event, Name, Data, Record>, -- The tree to run
	context: Context, -- The data shared by every state of this machine
	options: MachineOptions<Context, Event, Name, Data, Record>? -- The start time, hooks, random source, move limit and history
): Machine<Context, Event, Name, Data, Record>
```

Makes a machine and starts it: it enters the tree's `initial` state and its initial children at once, at
`options.at`. The fields of `options` are listed under [MachineOptions](/guide/machines#machineoptions).

Returns the started [`Machine`](/guide/machines).

| | Cause | Message |
| --- | --- | --- |
| <Badge type="danger" text="Error" /> | `tree` was not made with `tree` | `SuperState.new: the tree must be made with tree.` |
| <Badge type="danger" text="Error" /> | `options.maxMoves` is less than 1 | `SuperState.new: 'maxMoves' must be 1 or more.` |
| <Badge type="danger" text="Error" /> | `options.history` was not made with `history` | `SuperState.new: 'history' must be made with history.` |
| <Badge type="danger" text="Error" /> | `options.timeScale` is not more than 0 | `SuperState.new: 'timeScale' must be more than 0.` |
| <Badge type="danger" text="Error" /> | `options.trace` is less than 1 | `SuperState.new: 'trace' must be 1 or more.` |


## restore <Badge type="tip" text="Added in 0.1.0" />

```luau
S.restore(
	tree: Tree<Context, Event, Name, Data, Record>, -- The tree the snapshot was taken from
	context: Context, -- The data shared by every state of this machine
	snapshot: Snapshot<Name, Data>, -- What getSnapshot returned
	options: MachineOptions<Context, Event, Name, Data, Record>? -- As for new; the snapshot's time and time scale win
): Machine<Context, Event, Name, Data, Record>
```

Makes a machine that stands where [`getSnapshot`](/guide/machines#getsnapshot) was called: in the same states, with the
same runs, time, pause, time scale, cooldowns and remembered children. It resumes those states rather than entering
them, so no `onStart`, `record` or hook runs. Each state's [memory](/guide/states#memory) is made again by its factory,
from the context and the run's data.

The snapshot is checked against the tree first. See [Snapshots](/guide/machines#snapshots) for sending one to clients.

| | Cause | Message |
| --- | --- | --- |
| <Badge type="danger" text="Error" /> | `snapshot` is not a table with `runs` | `SuperState.restore: the snapshot must be made by getSnapshot.` |
| <Badge type="danger" text="Error" /> | `snapshot.runs` is empty | `SuperState.restore: the snapshot has no states, which a stopped machine gives.` |
| <Badge type="danger" text="Error" /> | A run's state is not at that depth, or not under the run before it | `SuperState.restore: '<name>' is not where the snapshot puts it in the tree.` |
| <Badge type="danger" text="Error" /> | A run's `cue` is not a cue of its state's timeline, or its `cueAt` is not a number | `SuperState.restore: the run of '<name>' has a cue its state's timeline does not have.` |
| <Badge type="danger" text="Error" /> | The last run's state has children | `SuperState.restore: the snapshot ends at '<name>', which holds other states.` |
| <Badge type="danger" text="Error" /> | A cooldown or remembered child names a state the tree does not hold there | `SuperState.restore: the snapshot has a cooldown for '<name>', which is not in the tree.` |

The errors of [`new`](#new) apply to `tree` and `options` as well, with `SuperState.restore` in place of
`SuperState.new`.

