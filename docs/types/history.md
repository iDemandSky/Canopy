---
title: History types
description: The types of a history's options and entries.
outline: [2, 3]
---

# History types

These are the types of a [history](/guide/history). Its methods are listed on the [History](/guide/history) page.

## HistoryOptions <Badge type="tip" text="Added in 0.1.0" />

```luau
type HistoryOptions<Name = string, Record = nil> = {
	limit: number?,
	entries: { HistoryEntry<Name, Record> }?,
}
```

What [`S.history`](/guide/history#history) is given.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `limit` | `number?` | `16` | How many entries it keeps, dropping the oldest. |
| `entries` | `{ HistoryEntry }?` | `nil` | Entries to start with, oldest first, such as those [`getEntries`](/guide/history#getentries) returned before a [restore](/guide/setup#restore). Each is copied. |

## HistoryEntry <Badge type="tip" text="Added in 0.1.0" />

```luau
type HistoryEntry<Name, Record> = {
	name: Name,
	record: Record,
	enteredAt: number,
	leftAt: number?,
}
```

| Field | Type | Description |
| --- | --- | --- |
| `name` | `Name` | The recorded state. |
| `record` | `Record` | What the state's `record` returned on entry. |
| `enteredAt` | `number` | When the state was entered. |
| `leftAt` | `number?` | When the state was left, or `nil` while the machine is still in it. |

Use `enteredAt` and `leftAt` to require that a sequence was done quickly enough. See the
[Combo](/examples/combo) example.
