---
title: About
description: What SuperState is and when to use it.
---

# SuperState

SuperState is a hierarchical state machine for Roblox, written in Luau. A state can hold child states, and a parent
state is called a **superstate**. For example, `fighting` can be the superstate of `choosing` and `attacking`.

::: warning In development
SuperState is in early development. Its API is not stable yet.
:::

## How it works

1. **Name your types.** `setup` takes the types of the shared context, the events and the state names, so the type
   checker can check everything built from it.
2. **Build a tree.** Describe the states once: their children, their durations, their own memory, and the events they
   handle. The tree is checked and frozen, so many machines can share it.
3. **Make a machine.** Each owner gets its own machine from the tree, with its own context.
4. **Process and send events.** Process the machine each frame to run timed states, and send events to it. An event goes
   to the innermost active state first, then outwards to its superstates.
