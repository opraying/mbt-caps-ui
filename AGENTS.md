# caps-ui (`mbt-caps-ui`)

Module `opraying/caps-ui` (`supported_targets = "native+js"`): zero-FFI Effect UI service `Layer` bindings (`CapsUi`) and direct `MountedNativeRoot` lifecycle hooks (`CapsUiNative`) over `opraying/caps/CapSession`.

## Layout

| Path            | Role                                                                          |
| --------------- | ----------------------------------------------------------------------------- |
| `CapsUi/`       | Pure `@Ui.CmdService` / `@Ui.SubService` / `@Ui.Layer` bindings over `CapSession` |
| `CapsUiNative/` | `attach_cap_session` wiring `MountedNativeRoot` flush and dispose hooks       |

## Invariants

- **Zero FFI and zero Hermes/WebGPU deps**: Neither package links native system frameworks or JS engines. `CapsUi` must depend only on `opraying/ui`, `opraying/host-value`, and `opraying/caps`.
- **Instance isolation**: Every layer captures an explicit `@CapSession.CapSession` handle and never reads process-global mutable capability state.
- **No machine-local paths or credentials**: Resolve tools via `PATH` and env vars; never hardcode machine-local paths.

## Forced Recipes

| #  | Situation                | Command (from repo root) | Forbidden substitutes |
| -- | ------------------------ | ------------------------ | --------------------- |
| R3 | Whole-module check       | `moon check --deny-warn --target native CapsUi CapsUiNative` and `--target js CapsUi CapsUiNative` | skipping `--deny-warn` |
| R4 | Unit tests               | `moon test -p opraying/caps-ui/CapsUi -p opraying/caps-ui/CapsUiNative --target native` and `--target js` | skipping js target |

## Guardrails

- Guard `MountedNativeRoot` after-flush hooks against re-entrant recursive flushes when pumping capability events triggers UI updates.

## Workspace & Temporary Files

- **Shared workspace**: Build/test via `source "$HOME/.cache/mbt/workspaces/core/env.sh"`. Never leave in-repo `_build/` or `.mooncakes/`.
- **Temp files (`scratchpad/`)**: Put temporary scripts or logs inside `scratchpad/` (gitignored & `.moonignore`d) — never `/tmp`, `$TMPDIR`, or `$HOME`.

## Development & Release Workflow

- **Daily loop**: Edit -> `moon fmt` -> `moon info CapsUi CapsUiNative` -> `moon check --deny-warn` -> `moon test` (`native` + `js`) -> commit with Conventional Commits.
- **No manual versioning**: Never bump `moon.mod` `version`, tag `v*`, or run `moon publish` manually; milestones are automated in `mbt-workspace`.
