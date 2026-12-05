---
title: Performance
description: What a machine costs per call and in memory, measured in Roblox Studio.
outline: [2, 3]
---

# Performance

These numbers come from the benchmark suite in the repository (`tests/bench` and `tests/memory`), run in Roblox Studio
with Lest. Each measurement runs over 1000 machines for 21 rounds. The tables give the fastest round and the median round,
in microseconds for one call, taken as the middle of three runs. Read them as a guide to which calls are cheap and which
are not: a different machine, or the same machine on another day, gives different numbers.

Recorded on 2026-12-05 at commit `77ff842`, in `benchmarks/0.1.0-features.json`.

## What to take from it

- **A machine that is waiting is almost free.** `process` on a machine with nothing due checks one cached time, about
  0.05 µs, however deep its states are. A [group](/guide/groups) does better still: a machine in it that is only waiting
  costs nothing per call, about 0.02 µs each when spread over a group of 1000.
- **A move costs under a microsecond.** Leaving and entering states makes a new run for each state entered, so moves
  allocate. Their medians vary more than their fastest rounds, because the garbage collector runs in some rounds.
- **Reading is cheap.** `isIn`, `getLeaf` and `getRun` do not allocate. `getPath`, `getRecords` and `getEntries`
  return copies, so they allocate a table.
- **A machine takes about 1.2 KB** with two flat states, and grows with the depth of the path it is in.

## Making and processing

| Measurement | Fastest (µs) | Median (µs) |
| --- | --- | --- |
| Make a machine, flat tree | 0.72 | 0.95 |
| Make a machine, three levels deep | 1.23 | 1.60 |
| Make a machine with a history | 0.93 | 1.33 |
| `process`, idle, no duration | 0.05 | 0.06 |
| `process`, idle, duration not ended | 0.06 | 0.06 |
| `process`, idle, three levels deep | 0.06 | 0.06 |
| `process`, an `onProcess` that stays | 0.15 | 0.17 |
| `process`, a time-up that moves | 0.87 | 1.31 |

## Events and moves

| Measurement | Fastest (µs) | Median (µs) |
| --- | --- | --- |
| `send`, no state handles it | 0.15 | 0.17 |
| `send`, a move | 0.65 | 0.92 |
| `send`, handled three levels up | 0.85 | 1.13 |
| `send`, a move into a state with memory | 0.65 | 1.12 |
| `goTo`, flat | 0.49 | 0.74 |
| `goTo`, into a timed state | 0.50 | 0.91 |
| `goTo`, with every hook | 0.60 | 1.29 |

## Reading

| Measurement | Fastest (µs) | Median (µs) |
| --- | --- | --- |
| `isIn` | 0.05 | 0.05 |
| `getLeaf` | 0.04 | 0.05 |
| `getPath` | 0.06 | 0.07 |
| `getRun` | 0.06 | 0.07 |

## History

| Measurement | Fastest (µs) | Median (µs) |
| --- | --- | --- |
| A move into a recorded state | 0.95 | 1.19 |
| `endsWith`, three records | 0.09 | 0.10 |
| `getRecords` | 0.75 | 1.17 |
| `getLast` | 0.11 | 0.22 |

## Groups

Per machine in a group of 1000, for one `group:process`.

| Measurement | Fastest (µs) | Median (µs) |
| --- | --- | --- |
| Every machine waiting | 0.02 | 0.02 |
| Every machine due, each moving | 1.24 | 1.52 |

## Memory

The bytes one newly made machine takes, with its runs. A machine that has moved is not measured: Roblox cannot force a
garbage collection, so the garbage its moves leave would land in another reading.

| Machine | Bytes |
| --- | --- |
| Two flat states | 1178 |
| Three levels deep | 1881 |
| In a state with memory | 1252 |
| With a history | 1789 |

## Running the benchmarks

With Roblox Studio installed, run `bench record` at the root of the repository to measure the current code, and
`bench compare <old> <new>` to compare two recordings. `benchmarks/README.md` describes both.
