///|
/// Errors returned by `PluginBundle` registration or installation.
#derive(Eq, Debug)
pub(all) enum PluginError {
  InvalidPluginName(String)
  DuplicatePlugin(String)
  InvalidCapNamespace(String, String)
  DuplicateCapNamespace(String)
  InvalidNativeViewName(String)
  DuplicateNativeView(String)
  InvalidKitHandlerTag(String, @UiKitAuthoring.RegisterError)
  DuplicateKitHandler(String)
  CapMountFailed(String, String)
  KitEnvError(@UiKitAuthoring.RegisterError)
}

///|
/// A self-contained third-party or feature extension combining:
/// - capability mounts (`CapMount` / `AnyMountedCap`)
/// - native custom leaf views (`ui:custom:<name>`)
/// - authoring `ComponentDef` installers for `KitEnv`
/// - `UiKitHostRegistry` custom handlers for Hermes/Guest (`<ns>:<Name>`)
/// - optional `Realization::System` components required from the host
pub struct FeaturePlugin[Node] {
  name : String
  version : String
  caps : Array[@CapMount.AnyMountedCap]
  native_views : Array[(String, @UiHostCore.HostCustomViewSpec[Node])]
  kit_defs : Array[
    (@UiKitAuthoring.ComponentRegistry) -> Result[
      Unit,
      @UiKitAuthoring.RegisterError,
    ],
  ]
  kit_handlers : Array[(String, @UiKitHost.KitComponentHandler)]
  system_components : Array[String]
}

///|
pub fn[Node] FeaturePlugin::new(
  name~ : String,
  version~ : String = "0.1.0",
  caps~ : Array[@CapMount.AnyMountedCap] = [],
  native_views~ : Array[(String, @UiHostCore.HostCustomViewSpec[Node])] = [],
  kit_defs~ : Array[
    (@UiKitAuthoring.ComponentRegistry) -> Result[
      Unit,
      @UiKitAuthoring.RegisterError,
    ],
  ] = [],
  kit_handlers~ : Array[(String, @UiKitHost.KitComponentHandler)] = [],
  system_components~ : Array[String] = [],
) -> FeaturePlugin[Node] {
  {
    name,
    version,
    caps,
    native_views,
    kit_defs,
    kit_handlers,
    system_components,
  }
}

///|
/// Composable, fail-fast registry of `FeaturePlugin[Node]` packages that installs
/// atomically into `CapSession`, `UiHostSession`, and `UiKitGuest::GuestKitOptions`.
pub struct PluginBundle[Node] {
  priv plugins : Array[FeaturePlugin[Node]]
}

///|
pub fn[Node] PluginBundle::new() -> PluginBundle[Node] {
  { plugins: [], }
}

///|
fn[Node] has_cap_ns(
  bundle : PluginBundle[Node],
  ns : String,
  extra : Array[String],
) -> Bool {
  if extra.contains(ns) {
    return true
  }
  for p in bundle.plugins {
    for c in p.caps {
      if c.ns == ns {
        return true
      }
    }
  }
  false
}

///|
fn[Node] has_native_view(
  bundle : PluginBundle[Node],
  name : String,
  extra : Array[String],
) -> Bool {
  if extra.contains(name) {
    return true
  }
  for p in bundle.plugins {
    for v in p.native_views {
      if v.0 == name {
        return true
      }
    }
  }
  false
}

///|
fn[Node] has_kit_handler(
  bundle : PluginBundle[Node],
  tag : String,
  extra : Array[String],
) -> Bool {
  if extra.contains(tag) {
    return true
  }
  for p in bundle.plugins {
    for h in p.kit_handlers {
      if h.0 == tag {
        return true
      }
    }
  }
  false
}

///|
/// Validate `plugin` atomically (unique plugin name, valid/unique cap namespaces,
/// valid/unique custom view names, and valid/unique Kit handler tags) and add it.
pub fn[Node] PluginBundle::add(
  self : PluginBundle[Node],
  plugin : FeaturePlugin[Node],
) -> Result[Unit, PluginError] {
  if plugin.name.is_empty() {
    return Err(InvalidPluginName(plugin.name))
  }
  for existing in self.plugins {
    if existing.name == plugin.name {
      return Err(DuplicatePlugin(plugin.name))
    }
  }
  let seen_caps : Array[String] = []
  for cap in plugin.caps {
    match @CapTable.validate_cap_ns(cap.ns) {
      Ok(_) => ()
      Err(msg) => return Err(InvalidCapNamespace(cap.ns, msg))
    }
    if has_cap_ns(self, cap.ns, seen_caps) {
      return Err(DuplicateCapNamespace(cap.ns))
    }
    seen_caps.push(cap.ns)
  }
  let seen_views : Array[String] = []
  for view in plugin.native_views {
    if view.0.is_empty() {
      return Err(InvalidNativeViewName(view.0))
    }
    if has_native_view(self, view.0, seen_views) {
      return Err(DuplicateNativeView(view.0))
    }
    seen_views.push(view.0)
  }
  let seen_handlers : Array[String] = []
  for entry in plugin.kit_handlers {
    match @UiKitAuthoring.validate_component_name(entry.0) {
      Ok(_) => ()
      Err(e) => return Err(InvalidKitHandlerTag(entry.0, e))
    }
    if has_kit_handler(self, entry.0, seen_handlers) {
      return Err(DuplicateKitHandler(entry.0))
    }
    seen_handlers.push(entry.0)
  }
  self.plugins.push(plugin)
  Ok(())
}

///|
pub fn[Node] PluginBundle::plugin_names(
  self : PluginBundle[Node],
) -> Array[String] {
  self.plugins.map(fn(p) { p.name })
}

///|
pub fn[Node] PluginBundle::cap_namespaces(
  self : PluginBundle[Node],
) -> Array[String] {
  let out : Array[String] = []
  for p in self.plugins {
    for c in p.caps {
      out.push(c.ns)
    }
  }
  out
}

///|
pub fn[Node] PluginBundle::native_view_names(
  self : PluginBundle[Node],
) -> Array[String] {
  let out : Array[String] = []
  for p in self.plugins {
    for v in p.native_views {
      out.push(v.0)
    }
  }
  out
}

///|
pub fn[Node] PluginBundle::kit_handler_tags(
  self : PluginBundle[Node],
) -> Array[String] {
  let out : Array[String] = []
  for p in self.plugins {
    for h in p.kit_handlers {
      out.push(h.0)
    }
  }
  out
}

///|
/// Atomically pre-flight and mount every plugin's capabilities into `caps`.
/// If any capability namespace conflicts (when `replace=false`), `caps` is left unchanged.
pub fn[Node] PluginBundle::install_caps(
  self : PluginBundle[Node],
  caps : @CapSession.CapSession,
  replace~ : Bool = false,
) -> Result[Unit, PluginError] {
  if caps.is_closed() {
    return Err(CapMountFailed("", "session is closed"))
  }
  for p in self.plugins {
    for c in p.caps {
      match @CapTable.validate_cap_ns(c.ns) {
        Ok(_) => ()
        Err(msg) => return Err(InvalidCapNamespace(c.ns, msg))
      }
      if !replace && caps.mount_by_ns(c.ns) is Some(_) {
        return Err(
          CapMountFailed(c.ns, "capability already registered: \{c.ns}"),
        )
      }
    }
  }
  for p in self.plugins {
    for c in p.caps {
      match caps.try_mount_erased(c, replace~) {
        Ok(_) => ()
        Err(msg) => return Err(CapMountFailed(c.ns, msg))
      }
    }
  }
  Ok(())
}

///|
/// Register every plugin's custom views (`ui:custom:<name>`) onto `session`.
pub fn[Node] PluginBundle::install_views(
  self : PluginBundle[Node],
  session : @UiHost.UiHostSession[Node],
) -> Unit {
  for p in self.plugins {
    for v in p.native_views {
      session.define_view(v.0, v.1)
    }
  }
}

///|
/// Register every plugin's custom views onto both a concrete `NativeViewHost`
/// surface and an optional `UiHostSession[Int32]`.
pub fn[H : @UiHostCore.NativeViewHost] PluginBundle::install_views_on_host(
  self : PluginBundle[Int32],
  host : H,
  session : @UiHost.UiHostSession[Int32]?,
) -> Unit {
  for p in self.plugins {
    for v in p.native_views {
      @UiHost.define_native_component(host, session, v.0, v.1)
    }
  }
}

///|
/// Build a `KitEnv` over `host_catalog_registry()` plus all plugin `ComponentDef`
/// installers and system realizations verified against `session`.
pub fn[Node] PluginBundle::build_kit_env(
  self : PluginBundle[Node],
  session : @UiHost.UiHostSession[Node],
  skin? : @UiKitSkinCore.Skin,
  strict~ : Bool = true,
) -> Result[@UiKitAuthoring.KitEnv, PluginError] {
  let reg = @UiKitHost.host_catalog_registry()
  for p in self.plugins {
    for installer in p.kit_defs {
      match installer(reg) {
        Ok(_) => ()
        Err(e) => return Err(KitEnvError(e))
      }
    }
  }
  let sys_comps : Array[String] = ["Switch"]
  for p in self.plugins {
    for c in p.system_components {
      if !sys_comps.contains(c) {
        sys_comps.push(c)
      }
    }
  }
  match
    @UiKitHost.authoring_system_env(
      session,
      skin?,
      registry=reg,
      components=sys_comps,
      strict~,
    ) {
    Ok(env) => Ok(env)
    Err(e) => Err(KitEnvError(e))
  }
}

///|
/// Assemble `GuestKitOptions` for `UiKitGuest::try_components_with` containing
/// the combined `KitEnv` and all plugin custom component handlers.
pub fn[Node] PluginBundle::guest_kit_options(
  self : PluginBundle[Node],
  session : @UiHost.UiHostSession[Node],
  skin? : @UiKitSkinCore.Skin,
  strict~ : Bool = true,
) -> Result[@UiKitGuest.GuestKitOptions, PluginError] {
  let kit_env = match self.build_kit_env(session, skin?, strict~) {
    Ok(env) => env
    Err(e) => return Err(e)
  }
  let custom_handlers : Array[(String, @UiKitHost.KitComponentHandler)] = []
  for p in self.plugins {
    for h in p.kit_handlers {
      custom_handlers.push(h)
    }
  }
  Ok(@UiKitGuest.GuestKitOptions::new(kit_env~, custom_handlers~))
}

///|
/// Generate combined TypeScript declarations (`HostCaps` + namespaces) for all
/// plugin capabilities in registration order.
pub fn[Node] PluginBundle::to_host_caps_dts(
  self : PluginBundle[Node],
  header? : String,
) -> String {
  let mounts : Array[@CapMount.AnyMountedCap] = []
  for p in self.plugins {
    for c in p.caps {
      mounts.push(c)
    }
  }
  @CapMount.render_host_caps_dts(mounts, header?)
}

///|
/// Generate `(ns, source)` MoonBit `--target js` guest facades for all plugin
/// capabilities in registration order.
pub fn[Node] PluginBundle::to_mbt_js_facades(
  self : PluginBundle[Node],
) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  for p in self.plugins {
    for c in p.caps {
      out.push((c.ns, c.to_mbt_js_facade()))
    }
  }
  out
}
