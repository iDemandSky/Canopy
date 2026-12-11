# Changelog

All notable changes to Canopy are listed here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and the versions follow [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Actors: `S.actor(tree, context, options)` makes a machine that lives on a [Jecs](https://github.com/Ukendio/jecs)
  entity, beside `S.new`. Its `send` puts the message in a mailbox that is handled on its next step, so actors never
  run inside each other. `S.send(entity, event, data)` sends to the actor on an entity.
- `Canopy.actors(world)`: the `Actor` component to query, `inState(name)` for a tag on every actor in a state,
  `step(now)` to step every actor of the world, `get`, `send` and `getSize`.
- `Canopy.world`, the world of actors made from a setup given no `world`, and `Canopy.isActor`.
- `world` in the options of `Canopy.setup`.

### Changed

- Canopy depends on Jecs.
- `events` in the options of `Canopy.setup` may be left out.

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

[0.2.1]: https://github.com/iDemandSky/Canopy/releases/tag/v0.2.1
[0.2.0]: https://github.com/iDemandSky/Canopy/releases/tag/v0.2.0
[0.1.0]: https://github.com/iDemandSky/Canopy/releases/tag/v0.1.0
