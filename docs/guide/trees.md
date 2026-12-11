---
title: Trees
description: Ask a tree about its states, and check whether a value was built by Canopy.
outline: [2, 3]
---

# Trees

A tree is built once with [`S.tree`](/guide/setup#tree) and shared by every machine made from it. It is frozen, and
its methods answer questions about its states without a machine.

The examples on this page use the tree from [Getting started](/guide/getting-started#build-a-tree), where `knockedBack`
holds `flying` and `groundImpact`.

## Tree methods

### hasState <Badge type="tip" text="Added in 0.1.0" />

```luau
tree:hasState(name: string): boolean
```

Returns whether the tree has a state named `name`, at any depth. `name` is any string, so use it to check a name that
comes from data.

### getPath <Badge type="tip" text="Added in 0.1.0" />

```luau
tree:getPath(name: Name): { Name }?
```

Returns the names from the outermost state down to `name`, or `nil` when the tree has no such state.
`tree:getPath("flying")` is `{ "knockedBack", "flying" }`. The table is frozen.

### getParent <Badge type="tip" text="Added in 0.1.0" />

```luau
tree:getParent(name: Name): Name?
```

Returns the state that holds `name`, or `nil` for an outermost state or a name the tree does not have.

### isWithin <Badge type="tip" text="Added in 0.1.0" />

```luau
tree:isWithin(name: Name, withinName: Name): boolean
```

Returns whether `name` is `withinName` or a state inside it. `tree:isWithin("flying", "knockedBack")` is `true`.

### getInfo <Badge type="tip" text="Added in 0.2.0" />

```luau
tree:getInfo(name: Name): Info?
```

Returns the [`info`](/guide/states#info) of `name`, or of the nearest state holding it that has one. `nil` when none of
them has `info`, or for a name the tree does not have. It answers as [`machine:getInfo`](/guide/machines#getinfo) would
while the machine is in `name`.

### encodeSnapshot <Badge type="tip" text="Added in 0.3.0" />

```luau
tree:encodeSnapshot(
	snapshot: Snapshot<Name, Data> -- Made by getSnapshot on a machine of this tree
): buffer -- The snapshot, packed
```

Packs a [snapshot](/guide/machines#snapshots) into a `buffer`, to send many machines' states over the network for less
than the snapshot's tables. Each state's name becomes its place in the tree's names, sorted, so the side that decodes it
must build the same tree. A machine in one state with no data packs into 25 bytes; each further run adds 12 or more.

Each run's `data` must be `nil`, a boolean, a number or a string. Numbers keep their full precision.

| | Cause | Message |
| --- | --- | --- |
| <Badge type="danger" text="Error" /> | `snapshot` is not a table with `runs` and `time` | `Canopy.encodeSnapshot: the snapshot must be made by getSnapshot.` |
| <Badge type="danger" text="Error" /> | A run's `data` is a table, an `Instance` or another type that cannot be packed | ``Canopy.encodeSnapshot: the data of '<name>' is a <type>. Only nil, booleans, numbers and strings can be encoded.`` |
| <Badge type="danger" text="Error" /> | A run or a cooldown names a state the tree does not have | `Canopy.encodeSnapshot: '<name>' is not in the tree.` |
| <Badge type="danger" text="Error" /> | A remembered child names a state the tree does not have | `Canopy.encodeSnapshot: '<name>' remembers '<child>', which is not in the tree.` |
| <Badge type="danger" text="Error" /> | The snapshot has more than 255 runs | `Canopy.encodeSnapshot: the snapshot has more than 255 runs.` |
| <Badge type="danger" text="Error" /> | The tree has more than 65535 states | `Canopy.encodeSnapshot: the tree has more than 65535 states.` |

### decodeSnapshot <Badge type="tip" text="Added in 0.3.0" />

```luau
tree:decodeSnapshot(
	data: buffer -- Made by encodeSnapshot on the same tree
): Snapshot<Name, Data> -- The snapshot it holds, to give to restore
```

Reads back the snapshot that [`encodeSnapshot`](#encodesnapshot) packed. Give it to [`S.restore`](/guide/setup#restore),
which checks it against the tree as it checks any snapshot.

| | Cause | Message |
| --- | --- | --- |
| <Badge type="danger" text="Error" /> | `data` is not a buffer | `Canopy.decodeSnapshot: takes a buffer made by encodeSnapshot.` |
| <Badge type="danger" text="Error" /> | `data` was made by another tree, by another version of Canopy's encoding, or is cut short | `Canopy.decodeSnapshot: the buffer is not a snapshot of this tree.` |

## Checking objects

Each object Canopy builds carries a private identifier, compared by identity, so a hand-written table with the
same fields is never taken for one. `S.tree` and `S.new` use these checks to refuse anything Canopy did not build.

### isState <Badge type="tip" text="Added in 0.1.0" />

```luau
Canopy.isState(value: unknown): boolean
```

Returns whether `value` was made by `state` or `withMemory`.

### isTree <Badge type="tip" text="Added in 0.1.0" />

```luau
Canopy.isTree(value: unknown): boolean
```

Returns whether `value` was made by `tree`.

### isGoTo <Badge type="tip" text="Added in 0.1.0" />

```luau
Canopy.isGoTo(value: unknown): boolean
```

Returns whether `value` was made by `goTo`.

### isStay <Badge type="tip" text="Added in 0.1.0" />

```luau
Canopy.isStay(value: unknown): boolean
```

Returns whether `value` was made by `stay`.

### isMachine <Badge type="tip" text="Added in 0.1.0" />

```luau
Canopy.isMachine(value: unknown): boolean
```

Returns whether `value` was made by `new`.

### isHistory <Badge type="tip" text="Added in 0.1.0" />

```luau
Canopy.isHistory(value: unknown): boolean
```

Returns whether `value` was made by `history`.

### isValidDuration <Badge type="tip" text="Added in 0.1.0" />

```luau
Canopy.isValidDuration(duration: Duration): boolean
```

Returns whether `duration` is seconds (0 or more), or `{ min, max }` with `0 <= min <= max`. Use it to check a duration
that comes from data before building a state with it.
