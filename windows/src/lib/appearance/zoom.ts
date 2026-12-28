/**
 * The interface scale is a zoom on the root: `getBoundingClientRect`, `innerWidth` and pointer coordinates come in window
 * pixels, while `left`/`top`/`width` styles are written in zoomed ones. Divide by this before writing a measured position.
 */
export function interfaceZoom(node: Element = document.documentElement): number {
  return (node as Element & { currentCSSZoom?: number }).currentCSSZoom || 1;
}
