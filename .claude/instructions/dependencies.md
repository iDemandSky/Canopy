# Dependencies

The record of what `ember.toml` and `ember.lock` hold. Update it in the same commit that changes either file.

## Tools

| Tool | Pin | Used for |
| --- | --- | --- |
| Embr | installed globally | Tools and packages (`embr install`) |
| Larvae | `ember:larvae-luau/larvae@0.11.0` | `larvae process`, fmt, lint |
| Lest | `ember:lest-luau/lest@0.6.1` | Unit tests (native) and the Studio benchmarks |
| Rojo | `rojo-rbx/rojo@7.7.1` | `serve.cmd`, the bench place, `sourcemap.json` |
| luau-lsp | `ember:johnnymorganz/luau-lsp@1.70.1` | `typecheck.cmd` |

## Direct dependencies

| Package | Index | Constraint | Locked | Used for |
| --- | --- | --- | --- | --- |
| `ukendio/jecs` | Wally | `^1.0.15` | Not locked yet: run `embr install` | Actors (`src/Actor.luau`): each actor's entity, the `Actor` component and the `inState` tags. Required as `@packages/jecs` |

## Dev dependencies

| Package | Index | Constraint | Locked | Used for |
| --- | --- | --- | --- | --- |
| `pepeeltoro41/ui-labs` | Wally | `^` (any) | 2.4.2 | The stories in `stories/`, previewed with the UI Labs plugin |

## Transitive packages

None.

## Patches and overrides

None.
