///|
test "a further window opens with its content, or not at all" {
  let bundle = @CapBundle.NativeCapBundle::memory()
  @CapBundle.set_cap_bundle(bundle)
  defer @CapBundle.reset_cap_bundle()
  let open = fn() {
    @CapBundle.active_cap_bundle().window_manager.list_windows()
  }
  let content = fn() -> @Ui.ViewNode[Unit, @Ui.NoEnv] { @Ui.ViewNode::empty() }
  let spec = @Window.SecondaryWindowSpec::new("notes")
  assert_true(@CapsUi.open_window(spec, content) is Err(_))
  assert_eq(open(), [])
  let shown : Array[String] = []
  defer @CapsUi.set_window_presenter(None)
  @CapsUi.set_window_presenter(
    Some(
      @CapsUi.WindowPresenter((id, _) => {
        shown.push(id)
        true
      }),
    ),
  )
  assert_eq(@CapsUi.open_window(spec, content), Ok("notes"))
  assert_eq(shown, ["notes"])
  assert_eq(open(), ["notes"])
  @CapsUi.set_window_presenter(Some(@CapsUi.WindowPresenter((_, _) => false)))
  let other = @Window.SecondaryWindowSpec::new("other")
  assert_true(@CapsUi.open_window(other, content) is Err(_))
  assert_eq(open(), ["notes"])
}
