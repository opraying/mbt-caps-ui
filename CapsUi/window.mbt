///|
/// Shows `content` in the open further window `id`; `false` when it cannot.
pub(all) struct WindowPresenter(
  (String, () -> @Ui.ViewNode[Unit, @Ui.NoEnv]) -> Bool,
)

///|
let window_presenter : Ref[WindowPresenter?] = Ref(None)

///|
/// For the program that runs the app: how content gets into a further window.
/// `None` when it goes away.
pub fn set_window_presenter(presenter : WindowPresenter?) -> Unit {
  window_presenter.val = presenter
}

///|
/// Open a further window of the app that shows `content`, and return its id.
///
/// The content lives as long as the window and shares signals with the rest of
/// the app: what one window sets, the other shows. Close it with
/// `close_secondary_window`; `on_secondary_window_closed` tells when the user
/// did. `Err` where the platform cannot show content in a further window; no
/// window is left open then.
pub fn open_window(
  spec : @Window.SecondaryWindowSpec,
  content : () -> @Ui.ViewNode[Unit, @Ui.NoEnv],
) -> Result[String, String] {
  guard window_presenter.val is Some(present) else {
    return Err("no further windows with content on this platform")
  }
  // Out of sight until there is something to see.
  match @CapBundle.open_secondary_window({ ..spec, visible: false, }) {
    Ok(id) =>
      if (present.0)(id, content) {
        if spec.visible {
          ignore(@CapBundle.focus_secondary_window(id))
        }
        Ok(id)
      } else {
        ignore(@CapBundle.close_secondary_window(id))
        Err("the window \{id} could not show its content")
      }
    Err(_) as failed => failed
  }
}
