# opraying/caps-ui

Zero-FFI Effect UI (`opraying/ui`) `Layer` / `CmdService` / `SubService` bindings and `opraying/ui-native` lifecycle attachment over `opraying/caps/CapSession`.

## Packages

- `CapsUi`: typed `CmdService`, `SubService`, and `Layer` builders (`CapSessionCap`, `ClipboardCap`, `KvCap`, `TrayCap`, `HotkeysCap`, `AppLinksCap`) backed by `@CapSession.CapSession` with zero global state.
- `CapsUiNative`: Route-0 helper `attach_cap_session(root, caps)` wiring flush pumping and deterministic `dispose()` cleanup onto `@UiNativeReconciler.MountedNativeRoot`.
