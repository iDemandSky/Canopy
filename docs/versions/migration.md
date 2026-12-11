---
title: Migration
description: What to change in your code for each release of Canopy.
---

# Migration

Each release that changes the API in a way your code must follow gets a section here, latest first.

## 0.3.0 {#to-0-3-0}

Nothing to change. Every addition is new API, and a machine outside a group behaves as before. In a group that is
[paused or slowed](/guide/groups#pausing-and-slowing-a-group), a machine keeps its own pause and time scale apart from
the group's: it runs again once neither pauses it, and its durations run at its own scale times the group's.

## 0.2.0 {#to-0-2-0}

Nothing to change. `setup` takes an optional sixth type, `Info`, for the new [`info`](/guide/states#info) field, and
calls with five types keep working.

## 0.1.0 {#to-0-1-0}

The first release. There is nothing to migrate from.
