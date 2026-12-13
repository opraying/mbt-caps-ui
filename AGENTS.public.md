# opraying/caps-ui Consumer Guide

## Architecture

`opraying/caps-ui` bridges engine-agnostic capability sessions (`@CapSession.CapSession`) into `@Ui.UiComp` dependency injection (`@Ui.Layer`) and direct `@UiNativeReconciler.MountedNativeRoot` lifecycles without global singletons.

## Packages

- `opraying/caps-ui/CapsUi` (`native+js`)
- `opraying/caps-ui/CapsUiNative` (`native+js`)

## Common Usage Patterns

Provide per-window capabilities via `@Ui.UiComp::provide(comp, @CapsUi.tray_layer(caps))` and call `@CapsUiNative.attach_cap_session(root, caps)` for automatic flush pumping and teardown on dispose.

## Consumer Invariants & Pitfalls

- Call `@CapsUiNative.attach_cap_session` before emitting host events if `close_on_dispose=true`, so tearing down the native root cleanly closes the bound `CapSession`.
