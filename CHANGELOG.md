# Changelog

All notable changes to Canopy are listed here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and the versions follow [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.3.0] - 2026-12-11

### Added

- `machine:onEnter`, `onExit`, `onChanged` and `onEvent`: listen to a machine after it is made, such as from a UI. Each
  returns a function that disconnects the listener. A parallel has them too, listening on every region.
- `group:pause`, `resume`, `isPaused`, `setTimeScale` and `getTimeScale`: pause or slow every machine in a group, and
  each one added later. They stack with each machine's own pause and time scale.
- `group:getMachinesIn`, `countIn`, `getMachinesWithTag` and `countWithTag`: find the machines of a group in a state or
  with a tag. The state queries are indexed from the first time a state is asked for.
- `tree:encodeSnapshot` and `tree:decodeSnapshot`: pack a snapshot into a `buffer` for the network, and read it back.
  Run data must be nil, a boolean, a number or a string.
- `machine:describe` and `parallel:describe`: the machine as readable text for debugging, with its path, the time each
  state has left, its tags, pause, time scale, cooldowns, buffered events and latest trace.

### Changed

- A machine paused by both its owner and its group runs again only once both resume it. `machine:isPaused` is `true`
  while either pauses it.
- In a group with a time scale, a machine's durations run at its own scale times the group's. `machine:getTimeScale`
  and its snapshot keep only its own.
- A snapshot keeps only the owner's pause. A machine that only its group pauses is saved as if it resumed at its last
  process time.
- The README lists the new features, and links to the Typing page at its new place.

## [0.2.1] - 2026-12-06

### Changed

- The README and the docs site show the Canopy logo.

## [0.2.0] - 2026-12-06

### Added

- `info` on a state: fixed data such as an animation or a walk speed, shared by every machine of the tree. A state
  without it takes the `info` of the nearest state holding it. Read it with `machine:getInfo()` or
  `tree:getInfo(name)`.
- `Info`, a sixth type for `Canopy.setup` that types each state's `info`. Existing five-type calls keep working.

## [0.1.0] - 2026-12-06

The first release.

### Added

- `Canopy.setup`: the builders for one kind of machine, typed by its context, events, state names, event data and
  history records. Give `events` and `tags` to have every `on` key and tag checked when a state is built.
- `S.state` and `S.tree`: build a tree of nested states once and share it. A state can have a `duration` (fixed or a
  random range) with `onTimeUp`, a `timeline`, a `cooldown`, a `canEnter` condition, `tags`, and `remember` to enter
  the child it was last in.
- `S.withMemory`: give a state its own data, made fresh on each entry, with its type inferred from the factory.
- `S.goTo` and `S.stay`: what a handler returns to move, or to take an event without moving.
- `S.new` and `S.restore`: make a machine, or rebuild one from a snapshot. Events go to the innermost active state
  first, then outwards to each parent state.
- Machine methods: `send` (with an optional input buffer), `process`, `goTo`, `stop`, `pause`, `resume`,
  `setTimeScale`, `resetCooldown`, `forget`, `isIn`, `hasTag`, `canSend`, `getPath`, `getLeaf`, `getRun`,
  `getSnapshot`, `getTrace` and more.
- `S.history`: record chosen states with the data they were given, and check a sequence with `endsWith`.
- `S.group`: process many machines with one call, at no cost for a machine that is only waiting.
- `S.parallel`: run several trees side by side on one context, such as movement and combat.
- `Canopy.isState`, `isTree`, `isGoTo`, `isStay`, `isMachine`, `isHistory`, `isGroup`, `isParallel` and
  `isValidDuration`: check what a value is.

[0.3.0]: https://github.com/iDemandSky/Canopy/releases/tag/v0.3.0
[0.2.1]: https://github.com/iDemandSky/Canopy/releases/tag/v0.2.1
[0.2.0]: https://github.com/iDemandSky/Canopy/releases/tag/v0.2.0
[0.1.0]: https://github.com/iDemandSky/Canopy/releases/tag/v0.1.0
