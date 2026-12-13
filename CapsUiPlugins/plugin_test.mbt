///|
priv struct CameraAiHost {
  mut model : String
  queue : Array[@CapMount.CapEvent]
}

///|
priv enum CameraAppMsg {
  RunDetect
  DetectDone(String)
  Streamed(Json)
  ZoomRejected
  CapFailed(@CapError.CapError)
}

///|
test "PluginBundle validates plugin names, namespaces, view names, kit tags, and atomic install_caps" {
  let bundle : @CapsUiPlugins.PluginBundle[Int32] = @CapsUiPlugins.PluginBundle::new()
  let noop_slot : @CapMount.CapSlot[Unit] = @CapMount.CapSlot::new(
    "com.acme.one",
  )
  let ok_table : @CapTable.CapTable[Unit] = @CapTable.CapTable::new(
    "com.acme.one",
    [],
  )
  let ok_cap = @CapMount.CapMount::new(ok_table, make_host=fn() { () }).erase(
    slot=noop_slot,
  )
  let handler = @UiKitHost.KitComponentHandler::make(render=fn(_ctx) {
    @Ui.ViewBuilder::make("ui:box").to_node()
  })

  // Empty plugin name rejected
  assert_true(
    bundle.add(@CapsUiPlugins.FeaturePlugin::new(name=""))
    is Err(InvalidPluginName("")),
  )

  // Invalid cap namespace rejected
  let bad_table : @CapTable.CapTable[Unit] = @CapTable.CapTable::new(
    "com.acme.bad-ns",
    [],
  )
  let bad_cap = @CapMount.CapMount::new(bad_table, make_host=fn() { () }).erase()
  assert_true(
    bundle.add(
      @CapsUiPlugins.FeaturePlugin::new(name="bad_cap", caps=[bad_cap]),
    )
    is Err(InvalidCapNamespace("com.acme.bad-ns", _)),
  )

  // Invalid kit tag rejected (`kit:` is reserved)
  assert_true(
    bundle.add(
      @CapsUiPlugins.FeaturePlugin::new(name="bad_kit", kit_handlers=[
        ("kit:Foo", handler),
      ]),
    )
    is Err(InvalidKitHandlerTag("kit:Foo", _)),
  )

  // Valid plugin installs cleanly
  assert_true(
    bundle.add(
      @CapsUiPlugins.FeaturePlugin::new(
        name="one",
        caps=[ok_cap],
        native_views=[
          ("acme:v1", @UiHostCore.HostCustomViewSpec::make(create=fn() { 1 })),
        ],
        kit_handlers=[("acme:One", handler)],
      ),
    )
    is Ok(_),
  )

  // Duplicate plugin / cap / view / handler fail fast
  assert_true(
    bundle.add(@CapsUiPlugins.FeaturePlugin::new(name="one"))
    is Err(DuplicatePlugin("one")),
  )
  assert_true(
    bundle.add(@CapsUiPlugins.FeaturePlugin::new(name="dup_cap", caps=[ok_cap]))
    is Err(DuplicateCapNamespace("com.acme.one")),
  )
  assert_true(
    bundle.add(
      @CapsUiPlugins.FeaturePlugin::new(name="dup_view", native_views=[
        ("acme:v1", @UiHostCore.HostCustomViewSpec::make(create=fn() { 2 })),
      ]),
    )
    is Err(DuplicateNativeView("acme:v1")),
  )
  assert_true(
    bundle.add(
      @CapsUiPlugins.FeaturePlugin::new(name="dup_kit", kit_handlers=[
        ("acme:One", handler),
      ]),
    )
    is Err(DuplicateKitHandler("acme:One")),
  )

  // Atomic install_caps pre-flight: adding a second plugin colliding with built-in "tray"
  // leaves neither cap mounted when pre-flight fails.
  let two_table : @CapTable.CapTable[Unit] = @CapTable.CapTable::new(
    "com.acme.two",
    [],
  )
  let two_cap = @CapMount.CapMount::new(two_table, make_host=fn() { () }).erase()
  let tray_table : @CapTable.CapTable[Unit] = @CapTable.CapTable::new("tray", [])
  let tray_cap = @CapMount.CapMount::new(tray_table, make_host=fn() { () }).erase()
  let bundle2 : @CapsUiPlugins.PluginBundle[Int32] = @CapsUiPlugins.PluginBundle::new()
  assert_true(
    bundle2.add(@CapsUiPlugins.FeaturePlugin::new(name="two", caps=[two_cap]))
    is Ok(_),
  )
  assert_true(
    bundle2.add(
      @CapsUiPlugins.FeaturePlugin::new(name="collide", caps=[tray_cap]),
    )
    is Ok(_),
  )
  let caps = @CapSession.CapSession::memory()
  assert_true(bundle2.install_caps(caps) is Err(CapMountFailed("tray", _)))
  // Pre-flight prevented partial installation of "com.acme.two"
  assert_true(caps.mount_by_ns("com.acme.two") is None)
  caps.close()
}

///|
test "Third-party CameraAi FeaturePlugin spans CapSession (Mode 3 + wake), HostCustomViewSpec rollback, UiKitHost slot/command, GuestKitOptions, and TS/MBT codegen" {
  let camera_slot : @CapMount.CapSlot[CameraAiHost] = @CapMount.CapSlot::new(
    "com.acme.camera_ai",
  )
  let camera_table : @CapTable.CapTable[CameraAiHost] = @CapTable.CapTable::new(
    "com.acme.camera_ai",
    version="1.0.0",
    doc="Third-party AI camera recognizer.",
    [
      @CapTable.OpSpec::new("setModel", args=[("model", Str)], ret=Bool, fn(
        h,
        args,
      ) {
        h.model = @HostValue.arg_str(args, 0)
        Ok(Bool(true))
      }),
      @CapTable.OpSpec::new("detectFrame", args=[("frame", Bytes)], ret=Str, fn(
        h,
        args,
      ) {
        let bytes = match args.get(0) {
          Some(Bytes(b)) => b
          _ => b""
        }
        Ok(
          Str(
            Json::object({
              "model": Json::string(h.model),
              "bytes": Json::number(bytes.length().to_double()),
            }).stringify(),
          ),
        )
      }),
    ],
    events=[
      @CapTable.EventSpec::new(
        "detection",
        Record([
          @CapTable.Field::new("label", Str),
          @CapTable.Field::new("score", Num),
        ]),
        survives_reload=true,
      ),
    ],
  )
  let camera_mount = @CapMount.CapMount::new(
    camera_table,
    make_host=fn() { { model: "yolo-v8", queue: [], } },
    take_events=fn(h) {
      let ev = h.queue.copy()
      h.queue.clear()
      ev
    },
    has_pending=fn(h) { !h.queue.is_empty() },
  )

  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=480.0,
    viewport_h=320.0,
  )
  let preview_emit : Ref[((@UiHostCore.HostEvent) -> Unit)?] = { val: None, }
  let applied_zooms : Array[Double] = []
  let preview_spec = @UiHostCore.HostCustomViewSpec::make(
    create=fn() { mock.alloc_custom_node("acme:camera_preview") },
    attach=fn(_node, emit) { preview_emit.val = Some(emit) },
    set_prop=fn(_node, prop) {
      match prop {
        CustomProp("zoom", Num(z)) => applied_zooms.push(z)
        _ => ()
      }
    },
    controlled_props=["zoom"],
  )

  let scanner_handler = @UiKitHost.KitComponentHandler::make(
    render=fn(ctx) {
      let model = ctx.prop_str("model", default="yolo-v8")
      let zoom = ctx.prop_num("zoom", default=1.0)
      @Ui.ViewBuilder::make("ui:vstack").children([
        @Ui.ViewBuilder::make("ui:custom:acme:camera_preview")
        .prop_str("testid", "cam-preview")
        .prop_str("model", model)
        .prop_num("zoom", zoom)
        .to_node(),
        ctx.slot_anchor("hud"),
      ])
    },
    command_value=fn(ctx, name, arg) {
      match name {
        "capture" => {
          ctx.emit("captured", [arg])
          Ok(Str("captured"))
        }
        _ => Err(UnsupportedAction(name))
      }
    },
  )

  let bundle : @CapsUiPlugins.PluginBundle[Int32] = @CapsUiPlugins.PluginBundle::new()
  assert_true(
    bundle.add(
      @CapsUiPlugins.FeaturePlugin::new(
        name="acme-camera-ai",
        version="1.0.0",
        caps=[camera_mount.erase(slot=camera_slot)],
        native_views=[("acme:camera_preview", preview_spec)],
        kit_handlers=[("acme:CameraScanner", scanner_handler)],
      ),
    )
    is Ok(_),
  )

  let caps = @CapSession.CapSession::memory()
  assert_true(bundle.install_caps(caps) is Ok(_))

  // Typed Mode 3 lookup + dynamic dispatch coexist on the same live host instance.
  assert_true(
    caps.dispatch("com.acme.camera_ai", "setModel", [Str("yolo-v11")])
    is Ok(Bool(true)),
  )
  let typed_host = caps.host(camera_slot).unwrap()
  assert_eq(typed_host.model, "yolo-v11")
  assert_true(
    caps.dispatch("com.acme.camera_ai", "detectFrame", [Bytes(b"\x01\x02\x03")])
    is Ok(Str("{\"model\":\"yolo-v11\",\"bytes\":3}")),
  )

  // Mount Effect UI root using preview view + CapSession subscription.
  let root_comp : @Ui.UiComp[
    Unit,
    String,
    CameraAppMsg,
    @Ui.Provided[@CapsUi.CapSessionCap],
  ] = @Ui.UiComp::make(
    "CameraApp",
    init=fn(ctx) { ctx.set("idle") },
    update=fn(ctx, msg) {
      match msg {
        RunDetect =>
          ctx.run_one(
            @CapsUi.cap_dispatch_cmd.issue_match(
              ("com.acme.camera_ai", "detectFrame", [Bytes(b"\xaa\xbb")]),
              on_success=fn(ret) {
                match ret {
                  Str(s) => DetectDone(s)
                  _ => DetectDone("other")
                }
              },
              on_failure=fn(e) { CapFailed(e) },
            ),
          )
        DetectDone(res) => ctx.set("op:" + res)
        Streamed(ev) => ctx.set("det:" + ev.stringify())
        ZoomRejected => ctx.set("zoom-rejected")
        CapFailed(e) => ctx.set("err:" + e.to_string())
      }
    },
    subscriptions=fn(_m, _p) {
      [@CapsUi.cap_channel_sub.subscribe("detection", fn(j) { Streamed(j) })]
    },
    view=fn(_h, state) {
      @Ui.ViewBuilder::make("ui:vstack").children([
        @Ui.ViewBuilder::make("ui:custom:acme:camera_preview")
        .prop_str("testid", "preview")
        .prop_num("zoom", 1.5)
        .on_with("change", fn(_) { Some(ZoomRejected) })
        .to_node(),
        @Ui.ViewBuilder::make("ui:label")
        .prop_str("testid", "status")
        .prop_str("text", state)
        .to_node(),
      ])
    },
  )

  let root = @UiNativeReconciler.mount_root_host(
    mock.host_ops(),
    root_comp.provide(@CapsUi.cap_session_layer(caps)),
    (),
    setup_session=fn(sess) { bundle.install_views_on_host(mock, Some(sess)) },
  )
  let _attached = @CapsUiNative.attach_cap_session(root, caps)
  root.flush()

  // Effect UI CmdService dispatches into third-party capability namespace.
  root.send(RunDetect)
  root.flush()
  let lbl = mock.node_by_testid("status").unwrap()
  match mock.prop_of(lbl, "text") {
    Some(Text(s)) => assert_true(s.contains("\"bytes\":2"))
    _ => fail("expected CmdService detect output on status label")
  }

  // Controlled zoom reverts rejected native ChangeNum(3.0) back to 1.5.
  assert_eq(applied_zooms, [1.5])
  preview_emit.val.unwrap()(ChangeNum(3.0))
  root.flush()
  assert_eq(applied_zooms, [1.5, 1.5])

  // Native background push wakes CapSession -> Effect UI status label updates.
  typed_host.queue.push({
    channel: "detection",
    payload: Json::object({
      "label": Json::string("person"),
      "score": Json::number(0.97),
    }),
  })
  caps.wake()
  match mock.prop_of(lbl, "text") {
    Some(Text(s)) => assert_true(s.contains("\"label\":\"person\""))
    _ => fail("expected detection payload on status label")
  }

  // Complex composite component registration + slot + command_value work via UiKitHostRegistry.
  let guest_opts = bundle
    .guest_kit_options(root.session(), strict=false)
    .unwrap()
  let kit_reg = @UiKitHost.UiKitHostRegistry::new(root.session())
  kit_reg.set_kit_env_before_mount(guest_opts.kit_env.unwrap())
  for h in guest_opts.custom_handlers {
    assert_true(kit_reg.register_component(h.0, h.1) is Ok(_))
  }
  let scanner_id = kit_reg.create("acme:CameraScanner").unwrap()
  let hud_id = root.session().create_node(Label)
  assert_true(
    kit_reg.insert_child(scanner_id, hud_id, Some("hud"), None) is Ok(_),
  )
  assert_true(
    kit_reg.command_value(scanner_id, "capture", Str("frame-42"))
    is Ok(Str("captured")),
  )
  assert_eq(kit_reg.drain_events(), [
    { node: scanner_id, name: "captured", args: [Str("frame-42")], },
  ])
  kit_reg.dispose()

  // Codegen outputs for TypeScript & MoonBit JS guests.
  let dts = bundle.to_host_caps_dts()
  assert_true(dts.contains("export declare namespace com_acme_camera_ai {"))
  assert_true(
    dts.contains(
      "\"com.acme.camera_ai\"?: typeof com_acme_camera_ai | undefined;",
    ),
  )
  let facades = bundle.to_mbt_js_facades()
  assert_eq(facades.length(), 1)
  assert_true(
    facades[0].1.contains(
      "pub extern \"js\" fn com_acme_camera_ai_detect_frame(frame : Bytes) -> String",
    ),
  )

  root.dispose()
  assert_true(caps.is_closed())
}
