interface ScrollContainer { scrollTop: number; scrollHeight: number; clientHeight: number }
interface AnimationFrames {
  request: (callback: FrameRequestCallback) => number;
  cancel: (id: number) => void;
}

// macOS centerCurrentLine uses spring(response: 0.65, dampingFraction: 0.94).
const response = 650;
const damping = 0.94;
const frequency = 2 * Math.PI / (response / 1000);
const dampedFrequency = frequency * Math.sqrt(1 - damping * damping);
function springProgress(milliseconds: number): number {
  const seconds = milliseconds / 1000;
  return 1 - Math.exp(-damping * frequency * seconds)
    * (Math.cos(dampedFrequency * seconds)
      + damping / Math.sqrt(1 - damping * damping) * Math.sin(dampedFrequency * seconds));
}
const finalProgress = springProgress(response);

/** Animates only the lyric container, with cancellable timing independent of WebView2. */
export class LyricScroller {
  private frame: number | null = null;
  private revision = 0;

  constructor(private frames: AnimationFrames = {
    request: callback => requestAnimationFrame(callback),
    cancel: id => cancelAnimationFrame(id),
  }) {}

  cancel(): void {
    ++this.revision;
    if (this.frame !== null) this.frames.cancel(this.frame);
    this.frame = null;
  }

  center(container: ScrollContainer, requestedTop: number, animate: boolean): void {
    this.cancel();
    const target = Math.max(0, Math.min(requestedTop, Math.max(0, container.scrollHeight - container.clientHeight)));
    const from = container.scrollTop;
    if (!animate || Math.abs(target - from) < 0.5) { container.scrollTop = target; return; }
    const revision = this.revision;
    let started: number | null = null;
    const step: FrameRequestCallback = timestamp => {
      if (revision !== this.revision) return;
      started ??= timestamp;
      const elapsed = Math.min(response, Math.max(0, timestamp - started));
      container.scrollTop = from + (target - from) * springProgress(elapsed) / finalProgress;
      if (elapsed < response) this.frame = this.frames.request(step);
      else { container.scrollTop = target; this.frame = null; }
    };
    this.frame = this.frames.request(step);
  }
}

/** The followed line rests slightly above centre so more upcoming lyrics stay visible. */
export const LYRIC_ANCHOR = 0.4;
/**
 * Scroll-only anticipation: the next line glides into place as the singer
 * enters. Highlight/focus keep the exact audio time and never light early.
 */
export const SCROLL_LOOKAHEAD_MS = 320;

/** Scroll offset that rests a row's centre on the anchor line of the container. */
export function lyricScrollTarget(scrollTop: number, rowTop: number, containerTop: number, clientHeight: number, rowHeight: number, anchor = LYRIC_ANCHOR): number {
  return scrollTop + rowTop - containerTop - clientHeight * anchor + rowHeight / 2;
}

/** Leading/trailing padding that lets the first and last rows reach the anchor. */
export function lyricEdges(height: number, timed: boolean, anchor = LYRIC_ANCHOR): { start: number; end: number } {
  if (!timed || !Number.isFinite(height) || height <= 0) return { start: 12, end: 12 };
  return { start: height * anchor, end: height * (1 - anchor) };
}

/**
 * Adds `event - lead` wake-ups to the clock boundaries so the anticipated
 * scroll target changes on time even on a static viewport. Returns sorted,
 * unique, non-negative boundaries; the input array is not modified.
 */
export function withLookahead(boundaries: readonly number[], events: readonly number[], lead: number): number[] {
  if (!(lead > 0) || !events.length) return boundaries as number[];
  const shifted = events.map(n => n - lead).filter(n => Number.isFinite(n) && n >= 0);
  return [...new Set([...boundaries, ...shifted])].sort((a, b) => a - b);
}
