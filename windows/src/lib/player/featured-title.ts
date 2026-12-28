import type { Credit } from '$lib/featured/artists';

/** «(feat. …)» at any place of a title, with the space before it and the guests it names. */
export interface FeaturedClause { start: number; end: number; credits: Credit[] }
export function featuredClause(title: string, credits: Credit[]): FeaturedClause | null {
  for (const match of title.matchAll(/\s*(?:\((?:feat\.?|ft\.?|featuring|with|con)\s[^()]*\)|\[(?:feat\.?|ft\.?|featuring|with|con)\s[^[\]]*\])/giu)) {
    const start = match.index, end = start + match[0].length, inside = credits.filter(credit => credit.start >= start && credit.end <= end);
    // The rest has to be a title by itself.
    if (inside.length && (title.slice(0, start) + title.slice(end)).trim()) return { start, end, credits: inside };
  }
  return null;
}

let context: CanvasRenderingContext2D | null | undefined;
function textWidth(node: HTMLElement, text: string): number {
  context ??= document.createElement('canvas').getContext('2d');
  if (!context) return 0;
  const style = getComputedStyle(node);
  context.font = `${style.fontWeight} ${style.fontSize} ${style.fontFamily}`;
  return context.measureText(text).width + (parseFloat(style.letterSpacing) || 0) * text.length;
}

export interface TitleRoomOptions { text: string; onFits: (fits: boolean) => void }
/**
 * Tells whether the whole title fits in its `[data-title-room]` ancestor (whose value is the px other things take there).
 * That box does not change with the title, so moving the guests out of it cannot flip the answer back.
 */
export function titleRoom(node: HTMLElement, initial: TitleRoomOptions) {
  let options = initial, destroyed = false;
  const room = node.closest<HTMLElement>('[data-title-room]');
  if (!room || typeof ResizeObserver === 'undefined') return {};
  function measure() {
    if (destroyed || !room?.clientWidth) return;
    options.onFits(textWidth(node, options.text) <= room.clientWidth - (Number(room.dataset.titleRoom) || 0));
  }
  const resize = new ResizeObserver(measure);
  resize.observe(room);
  void document.fonts?.ready.then(measure);
  measure();
  return { update(next: TitleRoomOptions) { const changed = next.text !== options.text; options = next; if (changed) measure(); }, destroy() { destroyed = true; resize.disconnect(); } };
}
