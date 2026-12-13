///|
/// Handle connecting a `@CapSession.CapSession` to a `@UiNativeReconciler.MountedNativeRoot`.
pub struct AttachedCapSession {
  priv session : @CapSession.CapSession
  priv detached : Ref[Bool]
  priv unhook_flush : () -> Unit
}

///|
/// Bind `caps` to `root`'s host session:
/// - After each UI flush, polls background capability tasks and pumps pending events.
/// - When `close_on_dispose` is `true` (default), disposing `root` detaches the
///   hook and closes `caps` deterministically.
pub fn[Node, Model, Msg] attach_cap_session(
  root : @UiNativeReconciler.MountedNativeRoot[Node, Model, Msg],
  caps : @CapSession.CapSession,
  close_on_dispose~ : Bool = true,
) -> AttachedCapSession {
  let detached : Ref[Bool] = { val: false, }
  let pumping : Ref[Bool] = { val: false, }
  let host_session = root.session()
  let unhook_flush = host_session.add_after_flush_hook(fn() {
    if !detached.val && !pumping.val && !caps.is_closed() {
      pumping.val = true
      caps.poll_tasks()
      ignore(caps.pump())
      pumping.val = false
    }
  })
  if close_on_dispose {
    host_session.add_dispose_hook(fn() {
      if !detached.val {
        detached.val = true
        unhook_flush()
      }
      caps.close()
    })
  }
  { session: caps, detached, unhook_flush, }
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
  }
}
