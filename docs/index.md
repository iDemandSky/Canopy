---
# https://vitepress.dev/reference/default-theme-home-page
layout: home

hero:
  name: SuperState
  text: A hierarchical state machine for Roblox.
  tagline: Nested states, timed states, and events that pass outwards from the innermost state.
  actions:
    - theme: brand
      text: Get started
      link: /guide/getting-started
    - theme: alt
      text: About
      link: /introduction/about

features:
  - title: Nested states
    details: A state can hold child states. Its parent, the superstate, handles what its children leave to it, so shared behaviour is written once.
  - title: Timed states
    details: Give a state a duration, fixed or a random range, and the machine moves on when it runs out.
  - title: Events from the inside out
    details: An event goes to the innermost active state first. A state that does not handle it passes it to its parent.
  - title: One tree, many machines
    details: Build a tree of states once and share it. Each character gets its own machine with its own context.
---
