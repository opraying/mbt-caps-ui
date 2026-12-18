# caps-ui (`mbt-caps-ui`)

Module `opraying/caps-ui` (`supported_targets = "native+js"`): zero-FFI Effect UI service `Layer` bindings (`CapsUi`) over `opraying/caps/CapSession`. (Native `MountedNativeRoot` and plugin host adapters live in `opraying/ui-native/{UiNativeCaps,UiNativePlugins}`.)

## Layout

| Path      | Role                                                                          |
| --------- | ----------------------------------------------------------------------------- |
| `CapsUi/`     | Pure `@Ui.CmdService` / `@Ui.SubService` / `@Ui.Layer` bindings over `CapSession` |
| `PluginSpec/` | Pure zero-host `FeaturePlugin[Node]` & `NapiAddonDecl` descriptors (`opraying/caps` + `ui-core` + `ui-kit`) |

## Invariants

- **Zero FFI and zero Hermes/WebGPU deps**: Neither package links native system frameworks or JS engines. `CapsUi` must depend only on `opraying/ui`, `opraying/host-value`, and `opraying/caps`; `PluginSpec` adds only pure protocol/kit contracts (`opraying/ui-core`, `opraying/ui-kit`).
- **Instance isolation**: Every layer captures an explicit `@CapSession.CapSession` handle and never reads process-global mutable capability state.
- **No machine-local paths or credentials**: Resolve tools via `PATH` and env vars; never hardcode machine-local paths.

## Forced Recipes

| #  | Situation                | Command (from repo root) | Forbidden substitutes |
| -- | ------------------------ | ------------------------ | --------------------- |
| R3 | Whole-module check       | `moon check --deny-warn --target native CapsUi PluginSpec` and `--target js CapsUi PluginSpec` | skipping `--deny-warn` |
| R4 | Unit tests               | `moon test --target native CapsUi PluginSpec` and `--target js CapsUi PluginSpec` | skipping js target |

## Guardrails

- Keep `opraying/caps-ui` strictly free of `ui-host`, `ui-native`, Hermes, and OS FFI imports.

## Workspace & Temporary Files

- **Shared workspace**: Build/test via `source "$HOME/.cache/mbt/workspaces/core/env.sh"`. Never leave in-repo `_build/` or `.mooncakes/`.
- **Temp files (`scratchpad/`)**: Put temporary scripts or logs inside `scratchpad/` (gitignored & `.moonignore`d) — never `/tmp`, `$TMPDIR`, or `$HOME`.
- **Ephemeral workspaces (exception, must expire)**: A non-core workspace is allowed ONLY for an isolated branch override, a custom member subset absent from core, or parallel-session isolation. It MUST be named with task + date (`$HOME/.cache/mbt/workspaces/<task>-<MMDD>` or `scratchpad/<task>-ws-<MMDD>`) and MUST be deleted at task end. Backstop collector: `mbt-workspace ws gc --clean` (default expiry 48h; `core` and `proofs/` are never collected). Unnamed or undated workspaces are garbage by definition.
- **Task-end cleanup contract (proof-only retention)**: A task is NOT done until cleanup runs. Delete every build workspace/directory you created (cache workspaces, trial `*-ws` dirs, in-repo `_build/`, introduced `node_modules/`/`target/`), then run `mbt-workspace ws hygiene --clean`. Retain ONLY acceptance/handoff proof under `scratchpad/proofs/<MMDD>-<task>/`: screenshots of finished pages, trimmed logs for failures/blockers, and a short report — enough for a human to verify the result and continue the work. Limits per proof dir: at most 20 files and 100 MB total (one representative screenshot per page; tail logs and redact secrets). Everything else left in `scratchpad/` becomes garbage. The final reply MUST carry a cleanup line — `Cleanup: deleted <dirs>; proofs retained at <path> (<n> files, <size>)` — no cleanup line means the task is incomplete.

## Development & Release Workflow

- **Daily loop**: Edit -> `moon fmt` -> `moon info CapsUi` -> `moon check --deny-warn` -> `moon test` (`native` + `js`) -> commit with Conventional Commits.
- **No manual versioning**: Never bump `moon.mod` `version`, tag `v*`, or run `moon publish` manually; milestones are automated in `mbt-workspace`.
