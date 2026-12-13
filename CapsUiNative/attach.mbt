///|
/// Handle connecting a `@CapSession.CapSession` to a `@UiNativeReconciler.MountedNativeRoot`.
pub struct AttachedCapSession {
  priv session : @CapSession.CapSession
  priv detached : Ref[Bool]
  priv unhook_flush : () -> Unit
  priv unbind_wake : () -> Unit
}

///|
/// Bind `caps` to `root`'s host session:
/// - After each UI flush, polls background capability tasks and drains cascading pump rounds.
/// - When `bind_wake` is `true` (default), sets `caps.set_wake(...)` so background task
///   completions or OS events pump `caps` and flush dirty UI updates even when idle.
/// - When `close_on_dispose` is `true` (default), disposing `root` detaches hooks and
///   closes `caps` deterministically unless `detach()` was already called.
pub fn[Node, Model, Msg] attach_cap_session(
  root : @UiNativeReconciler.MountedNativeRoot[Node, Model, Msg],
  caps : @CapSession.CapSession,
  close_on_dispose~ : Bool = true,
  bind_wake~ : Bool = true,
) -> AttachedCapSession {
  let detached : Ref[Bool] = { val: false, }
  let pumping : Ref[Bool] = { val: false, }
  let host_session = root.session()
  let drain = fn() {
    if detached.val || pumping.val || caps.is_closed() {
      return
    }
    pumping.val = true
    defer {
      pumping.val = false
    }
    let mut rounds = 0
    while rounds < 8 && !detached.val && !caps.is_closed() {
      caps.poll_tasks()
      let emitted = caps.pump()
      if emitted.is_empty() && !caps.has_pending() {
        break
      }
      rounds += 1
    }
  }
  let unhook_flush = host_session.add_after_flush_hook(drain)
  let unbind_wake = if bind_wake {
    caps.set_wake(fn() {
      if !detached.val && !pumping.val && !caps.is_closed() {
        drain()
        if root.needs_flush() {
          root.flush()
        }
      }
    })
    fn() { caps.set_wake(fn() { () }) }
  } else {
    fn() { () }
  }
  if close_on_dispose {
    host_session.add_dispose_hook(fn() {
      if !detached.val {
        detached.val = true
        unhook_flush()
        unbind_wake()
        caps.close()
      }
    })
  }
  { session: caps, detached, unhook_flush, unbind_wake, }
}

///|
pub fn AttachedCapSession::session(
  self : AttachedCapSession,
) -> @CapSession.CapSession {
  self.session
}

///|
/// Explicitly pump tasks, deliver events, and advance frame-synchronized streams;
/// returns `true` if a follow-up frame wakeup is requested.
pub fn AttachedCapSession::step_frame(self : AttachedCapSession) -> Bool {
  if self.detached.val || self.session.is_closed() {
    return false
  }
  self.session.poll_tasks()
  ignore(self.session.pump())
  self.session.step_frame()
}

///|
/// Detach the flush hook without closing the underlying `CapSession` (idempotent).
pub fn AttachedCapSession::detach(self : AttachedCapSession) -> Unit {
  if !self.detached.val {
    self.detached.val = true
    (self.unhook_flush)()
    (self.unbind_wake)()
  }
}
