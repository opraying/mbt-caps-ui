///|
priv enum RootTrayMsg {
  Create
  Created(Bool)
  Clicked(Json)
  Failed(@CapError.CapError)
}

///|
test "attach_cap_session pumps events on flush/step_frame and closes CapSession on root dispose" {
  let td = @Tray.MemoryTrayDriver::new()
  let caps = @CapSession.CapSession::new({
    ..@CapBundle.NativeCapBundle::memory(),
    tray: td,
  })
  let comp : @Ui.UiComp[
    Unit,
    String,
    RootTrayMsg,
    @Ui.Provided[@CapsUi.TrayCap],
  ] = @Ui.UiComp::make(
    "NativeTrayApp",
    init=fn(ctx) { ctx.set("idle") },
    update=fn(ctx, msg) {
      match msg {
        Create =>
          ctx.run_one(
            @CapsUi.tray_create_cmd.issue_match(
              ("dock", Some("Dock")),
              on_success=fn(ok) { Created(ok) },
              on_failure=fn(e) { Failed(e) },
            ),
          )
        Created(ok) => ctx.set("ready:\{ok}")
        Clicked(ev) => ctx.set("clicked:\{ev.stringify()}")
        Failed(e) => ctx.set("err:\{e}")
      }
    },
    subscriptions=fn(_m, _p) {
      [@CapsUi.tray_events_sub.subscribe((), fn(j) { Clicked(j) })]
    },
    view=fn(_h, txt) {
      @Ui.ViewBuilder::make("ui:label")
      .prop_str("testid", "tray-status")
      .prop_str("text", txt)
      .to_node()
    },
  )
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=480.0,
    viewport_h=320.0,
  )
  let root = @UiNativeReconciler.mount_root_host(
    mock.host_ops(),
    comp.provide(@CapsUi.tray_layer(caps)),
    (),
  )
  let attached = @CapsUiNative.attach_cap_session(root, caps)
  root.send(Create)
  root.flush()
  assert_eq(td.active_count(), 1)
  assert_true(
    caps.dispatch("tray", "setMenu", [
      Str("dock"),
      Str("[{\"id\":\"prefs\",\"label\":\"Prefs\"}]"),
    ])
    is Ok(Bool(true)),
  )
  let native_id = caps.host(@CapSession.tray_slot).unwrap().native_id("dock")
  assert_true(td.simulate_item_click(native_id, "prefs"))
  ignore(attached.step_frame())
  root.flush()
  let lbl = mock.node_by_testid("tray-status").unwrap()
  match mock.prop_of(lbl, "text") {
    Some(Text(s)) => assert_true(s.contains("\"itemId\":\"prefs\""))
    _ => fail("expected text prop on tray-status")
  }
  root.dispose()
  assert_true(caps.is_closed())
  assert_eq(td.active_count(), 0)
}
