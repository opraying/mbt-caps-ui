///|
priv enum ClipMsg {
  Write(String)
  Read
  GotRead(String)
  Failed(@CapError.CapError)
}

///|
priv enum TrayMsg {
  Create
  Created(Bool)
  TrayEv(Json)
  Failed(@CapError.CapError)
}

///|
test "CapsUi layers isolate Clipboard and Tray per CapSession instance" {
  let td = @Tray.MemoryTrayDriver::new()
  let s1 = @CapSession.CapSession::new({
    ..@CapBundle.NativeCapBundle::memory(),
    tray: td,
  })
  let s2 = @CapSession.CapSession::new({
    ..@CapBundle.NativeCapBundle::memory(),
    tray: td,
  })

  let clip_comp : @Ui.UiComp[
    Array[String],
    String,
    ClipMsg,
    @Ui.Provided[@CapsUi.ClipboardCap],
  ] = @Ui.UiComp::make(
    "ClipProbe",
    init=fn(ctx) { ctx.set("") },
    update=fn(ctx, msg) {
      match msg {
        Write(s) =>
          ctx.run_one(
            @CapsUi.clipboard_write_cmd.issue_match(
              s,
              on_success=fn(_) { Read },
              on_failure=fn(e) { Failed(e) },
            ),
          )
        Read =>
          ctx.run_one(
            @CapsUi.clipboard_read_cmd.issue_match(
              (),
              on_success=fn(v) { GotRead(v) },
              on_failure=fn(e) { Failed(e) },
            ),
          )
        GotRead(v) => {
          ctx.props().push(v)
          ctx.set(v)
        }
        Failed(e) => {
          ctx.props().push(e.to_string())
          ctx.set(ctx.model())
        }
      }
    },
    view=fn(h, v) { h.text(v) },
  )

  let log1 : Array[String] = []
  let log2 : Array[String] = []
  let t1 = @Ui.MountedTree::mount(
    clip_comp.provide(@CapsUi.clipboard_layer(s1)),
    log1,
    @Ui.RuntimeContext::new(),
  )
  let t2 = @Ui.MountedTree::mount(
    clip_comp.provide(@CapsUi.clipboard_layer(s2)),
    log2,
    @Ui.RuntimeContext::new(),
  )
  t1.send(Write("from-1"))
  t2.send(Write("from-2"))
  assert_eq(log1, ["from-1"])
  assert_eq(log2, ["from-2"])
  t1.dispose()
  t2.dispose()

  let tray_log1 : Array[String] = []
  let tray_log2 : Array[String] = []
  let tray_comp : @Ui.UiComp[
    Array[String],
    Int32,
    TrayMsg,
    @Ui.Provided[@CapsUi.TrayCap],
  ] = @Ui.UiComp::make(
    "TrayProbe",
    init=fn(ctx) { ctx.set(0) },
    update=fn(ctx, msg) {
      match msg {
        Create =>
          ctx.run_one(
            @CapsUi.tray_create_cmd.issue_match(
              ("main", Some("App")),
              on_success=fn(ok) { Created(ok) },
              on_failure=fn(e) { Failed(e) },
            ),
          )
        Created(ok) => {
          ctx.props().push("created:\{ok}")
          ctx.set(ctx.model() + 1)
        }
        TrayEv(payload) => {
          ctx.props().push(payload.stringify())
          ctx.set(ctx.model() + 1)
        }
        Failed(e) => {
          ctx.props().push(e.to_string())
          ctx.set(ctx.model())
        }
      }
    },
    subscriptions=fn(_m, _p) {
      [@CapsUi.tray_events_sub.subscribe((), fn(j) { TrayEv(j) })]
    },
    view=fn(h, n) { h.text(n.to_string()) },
  )

  let rt1 = @Ui.MountedTree::mount(
    tray_comp.provide(@CapsUi.tray_layer(s1)),
    tray_log1,
    @Ui.RuntimeContext::new(),
  )
  let rt2 = @Ui.MountedTree::mount(
    tray_comp.provide(@CapsUi.tray_layer(s2)),
    tray_log2,
    @Ui.RuntimeContext::new(),
  )
  ignore(rt1.render())
  ignore(rt2.render())
  rt1.send(Create)
  rt2.send(Create)
  assert_true(
    s1.dispatch("tray", "setMenu", [
      Str("main"),
      Str("[{\"id\":\"open\",\"label\":\"Open\"}]"),
    ])
    is Ok(Bool(true)),
  )
  let native_id_1 = s1.host(@CapSession.tray_slot).unwrap().native_id("main")
  assert_true(td.simulate_item_click(native_id_1, "open"))
  ignore(s1.pump())
  ignore(s2.pump())
  assert_eq(tray_log1.length(), 2)
  assert_true(tray_log1[1].contains("\"trayId\":\"main\""))
  assert_eq(tray_log2, ["created:true"])

  // Launch deep-link replay through AppLinksLayer without touching any global state.
  let links = @AppLinks.DeepLinkHost::new()
  links.push_url("myapp://launch/item")
  let bundle_links : @CapBundle.NativeCapBundle = {
    ..@CapBundle.NativeCapBundle::memory(),
    app_links: links,
  }
  let s_links = @CapSession.CapSession::new(bundle_links)
  let seen_urls : Array[String] = []
  let link_comp : @Ui.UiComp[
    Array[String],
    Int32,
    Json,
    @Ui.Provided[@CapsUi.AppLinksCap],
  ] = @Ui.UiComp::make(
    "LinkProbe",
    init=fn(ctx) { ctx.set(0) },
    update=fn(ctx, pl) {
      ctx.props().push(pl.stringify())
      ctx.set(ctx.model() + 1)
    },
    subscriptions=fn(_m, _p) {
      [@CapsUi.deep_link_events_sub.subscribe((), fn(j) { j })]
    },
    view=fn(h, n) { h.text(n.to_string()) },
  )
  let rl = @Ui.MountedTree::mount(
    link_comp.provide(@CapsUi.app_links_layer(s_links)),
    seen_urls,
    @Ui.RuntimeContext::new(),
  )
  ignore(rl.render())
  ignore(s_links.pump())
  assert_true(
    seen_urls.length() == 1 && seen_urls[0].contains("myapp://launch/item"),
  )
  rl.dispose()
  rt1.dispose()
  rt2.dispose()
  s_links.close()
  s1.close()
  s2.close()
}
