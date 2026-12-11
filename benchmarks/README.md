# Benchmark recordings

Each `<name>.json` here holds the `[bench]` lines of `lest bench` and `lest memory`, recorded for one version of
Canopy. Comparing two of them shows what a change made faster or slower, without measuring the old code again by
hand.

The suites run in Roblox Studio (Lest's `studio` backend), so a recording can only be made on a machine that has it.

## What is measured

- `tests/bench/`: the time of one call, over 1000 machines per round. Each measurement runs 21 rounds, throws the first
  away, and records the median and the fastest round. It covers making machines, `process` (idle, waiting on a
  duration, polling `onProcess`, a time-up move), `send` (ignored, a move, a move handled three levels up, a move into
  a state with memory), `goTo` (with and without hooks), the queries, and the history. The actor measurements cover
  making actors, sending to a mailbox, `Canopy.step` (handling the mail, every actor waiting, every actor due), and
  `Canopy.query`. A call that covers every actor at once, such as a step or a query, is timed once per round and
  reported per actor.
- `tests/memory/`: the bytes one freshly made machine takes. Roblox cannot force a collection, so a reading waits until
  memory stops falling. Only fresh machines are measured, because the garbage a move leaves is collected at an unknown
  time and would land in another reading.

## Record

At the root, with Studio installed:

```sh
bench record
```

It runs `larvae process`, builds `.lest/canopy-bench.rbxlx` from `bench.project.json`, runs `lest bench` and
`lest memory` twice each, and writes `benchmarks/<version>.json`, where the version is the one in `ember.toml`. Every
measurement keeps the value of each run, so the file shows how much the runs differed. Recording again under the same
name replaces the file.

- `--runs 3` runs each suite three times.
- `--only bench` or `--only memory` runs one suite and keeps the other's numbers in the file.
- `--name <name>` writes `benchmarks/<name>.json` instead, for a recording that is not a release, such as one made
  before a change.
- `--skip-build` uses the test place as it is.

Run it with nothing else busy on the machine. A recording made on another machine is not comparable, so record every
version on the same one, and record the older version again when the machine changes.

## Compare

```sh
bench compare 0.1.0-baseline           # against the current version's recording
bench compare 0.1.0-baseline 0.1.0     # two recordings
bench compare 0.1.0-baseline --all     # every measurement, not only the flagged ones
bench list                             # the recordings, with their dates and commits
```

It prints a Markdown table. Every measurement is a cost (time or bytes), so higher is worse. A measurement is flagged
`worse` or `better` when its median moved by more than 25% (`--threshold` changes it) and the runs of the two
recordings do not overlap, because one run varies by about a quarter. Moves allocate, so their medians vary more than
the rest; their `fastest` is the steadier number to read.

A measurement that is only in one recording, such as a new benchmark, is listed under the table.

## When to record

- Before a release, on the commit being released, so the file matches the tag.
- Before and after a change that should move the speed or the memory, with `--name`, to put numbers in the commit
  message. Delete those extra files once the release has its own recording.
