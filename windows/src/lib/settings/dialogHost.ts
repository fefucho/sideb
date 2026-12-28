/** Moves a dialog out of the clipped Settings panel to its full-window backdrop, so it covers and centers over everything. */
export function settingsDialogHost(node: HTMLElement) {
  // Moving a node drops its focus, and the dialog has already focused its first button by now.
  const focused = node.contains(document.activeElement) ? document.activeElement as HTMLElement : null;
  (node.closest('[data-settings-root]') ?? document.body).append(node);
  focused?.focus();
  return { destroy: () => node.remove() };
}
