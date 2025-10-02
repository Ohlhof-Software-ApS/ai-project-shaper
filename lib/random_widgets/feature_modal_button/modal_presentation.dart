/// Defines how the features list should be presented to the user.
enum ModalPresentation {
  /// A traditional modal bottom sheet with a fixed height.
  bottomSheet,

  /// A draggable bottom sheet that cooperates with an inner scrollable.
  draggableBottomSheet,

  /// A centered dialog with constrained size.
  dialog,

  /// A dedicated full-screen page route with an AppBar.
  fullScreen,
}
