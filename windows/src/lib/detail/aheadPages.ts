/**
 * Playlist pages requested out of order because someone scrolled past what is loaded. Same rules as Mac
 * (`PlaylistAheadPages`): YouTube's rows also count unavailable songs, so these positions are provisional. They are
 * good to show and choose from, and they are dropped once the whole list is known.
 */
export interface AheadPage<T> { start: number; next: number; items: T[] }
/** What follows the loaded songs: `items` when they already arrived, only a count when they did not. */
export interface TrackSpan<T> { count: number; row: number; items: T[] | null }

interface Song { videoId: string }

/**
 * Drops what is already shown before `row`. Rows also count unavailable songs that never come in `items`, so the cut is
 * found through the last song shown and only computed without it.
 */
function skipTo<T extends Song>(page: AheadPage<T>, row: number, last?: T): AheadPage<T> {
  const limit = Math.min(row - page.start, page.items.length), missing = Math.max(0, page.next - page.start - page.items.length);
  let cut = limit;
  if (last) for (let index = limit - 1; index >= Math.max(0, limit - missing - 1); index--) if (page.items[index].videoId === last.videoId) { cut = index + 1; break; }
  return { start: row, next: page.next, items: page.items.slice(cut) };
}
/** Drops what is already shown from `row` on. */
function stopAt<T extends Song>(page: AheadPage<T>, row: number, first?: T): AheadPage<T> {
  const { start, next, items } = page, expected = Math.min(row - start, items.length), missing = Math.max(0, next - start - items.length);
  let cut = Math.min(expected, Math.max(0, items.length - (next - row)));
  if (first) for (let index = Math.max(0, expected - missing); index <= Math.min(expected, items.length - 1); index++) if (items[index].videoId === first.videoId) { cut = index; break; }
  return { start, next: row, items: items.slice(0, cut) };
}

export function insertAheadPage<T extends Song>(pages: AheadPage<T>[], page: AheadPage<T>): AheadPage<T>[] {
  if (page.next <= page.start || !page.items.length) return pages;
  const previous = pages.filter(other => other.start <= page.start).at(-1);
  if (previous && previous.next > page.start) {
    if (previous.next >= page.next) return pages;
    page = skipTo(page, previous.next, previous.items.at(-1));
  }
  const following = pages.find(other => other.start > page.start);
  if (following && following.start < page.next) page = stopAt(page, following.start, following.items[0]);
  // A gap with nothing but unavailable songs still counts as read: otherwise it would be requested forever.
  return [...pages, page].sort((left, right) => left.start - right.start);
}

/** Rows from `row` (where the loaded songs end, the last one being `last`) to `total`. */
export function trackTail<T extends Song>(pages: AheadPage<T>[], row: number, total: number, last?: T): TrackSpan<T>[] {
  const spans: TrackSpan<T>[] = [];
  let cursor = row;
  for (const page of pages) {
    if (page.next <= cursor || page.start >= total) continue;
    if (page.start > cursor) spans.push({ count: page.start - cursor, row: cursor, items: null });
    const items = page.start < cursor ? skipTo(page, cursor, last).items : page.items;
    if (items.length) spans.push({ count: items.length, row: Math.max(cursor, page.start), items });
    cursor = page.next;
  }
  if (cursor < total) spans.push({ count: total - cursor, row: cursor, items: null });
  return spans;
}

/** The span and offset at a position counted from the end of the loaded songs. */
export function locateTail<T>(spans: TrackSpan<T>[], offset: number): { span: TrackSpan<T>; offset: number } | null {
  if (offset < 0) return null;
  for (const span of spans) { if (offset < span.count) return { span, offset }; offset -= span.count; }
  return null;
}

/** Where a run of songs sits in the whole list. The hint is approximate and songs may repeat: the closest match wins. */
export function findRun<T extends { videoId: string }>(tracks: T[], run: T[], hint: number): number {
  let best = -1;
  if (!run.length) return best;
  for (let start = 0; start + run.length <= tracks.length; start++) {
    if (best >= 0 && Math.abs(start - hint) >= Math.abs(best - hint)) { if (start > hint) break; continue; }
    if (run.every((track, index) => tracks[start + index].videoId === track.videoId)) best = start;
  }
  return best;
}
