---
# https://vitepress.dev/reference/default-theme-home-page
layout: home

hero:
  image:
    light: /logo-light.svg
    dark: /logo-dark.svg
    alt: SuperState
  name: SuperState
  text: A hierarchical state machine for Roblox.
  tagline: Nested states, timed states, and events that pass outwards from the innermost state.
  actions:
    - theme: brand
      text: Get started
      link: /guide/getting-started
    - theme: alt
      text: Why SuperState
      link: /introduction/why

features:
  - title: Nested states
    details: A state can hold child states. Its parent, the superstate, handles what its children leave to it, so shared behaviour is written once.
  - title: Typed from end to end
    details: Name the context, events and states once. The analyzer then reports a misspelt state, an unknown event, or a wrong field in the context or a state's memory.
  - title: Memory for each state
    details: A state can keep data of its own, made fresh on each entry and dropped when it leaves, with its type inferred from the factory that makes it.
  - title: History of what happened
    details: Record the states you choose with the data they were given, and check the sequence, such as the skills of a combo before an ultimate.
  - title: Timed states
    details: Give a state a duration, fixed or a random range, and the machine moves on when it runs out.
  - title: Events from the inside out
    details: An event goes to the innermost active state first. A state that does not handle it passes it to its parent.
  - title: One tree, many machines
    details: Build a tree once and share it. Each owner gets its own machine, which reads no clock and is driven by the time you pass it.
---
