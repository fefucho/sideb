import { flushSync } from 'svelte';
import { ListMotion, REST_DELAY } from './listMotion';

/** Milliseconds per frame spent building items: little while something moves, more once it rests. */
export const MOVING_BUDGET = 2, REST_BUDGET = 6;
/** A list that moves right after a key is following the focus, which needs its row built already. */
export const KEY_DELAY = 120;

interface Clock { now(): number; frame(run: () => void): void; later(run: () => void, delay: number): unknown; cancel(timer: unknown): void }
const browser: Clock = {
  now: () => performance.now(), frame: run => { requestAnimationFrame(run); },
  later: (run, delay) => setTimeout(run, delay), cancel: timer => clearTimeout(timer as ReturnType<typeof setTimeout>)
};

/**
 * The one loading rule of the app (Mac: `ScrollHydration`): a list knows how many items it has, but only builds the
 * ones somebody gets to look at. Fast: nothing is built or requested, the places stay empty. Slow: whatever fits in a
 * couple of milliseconds per frame. At rest: everything in view. An item that was built never comes back here.
 *
 * There is a single instance because there is a single UI thread. It listens to every scroller of the window, vertical
 * and horizontal, so a new list registers nothing: it only wraps its items in `Hydrated`.
 */
export class Hydration {
  moving = false;
  fast = false;
  private motions = new WeakMap<object, ListMotion>();
  private queue = new Set<() => void>();
  private scheduled = false;
  private rest: unknown;
  private keyedAt = -Infinity;
  constructor(private clock: Clock = browser, private apply: (work: () => void) => void = work => flushSync(work)) {}

  /** Two positions close in time are scrolling; a lone jump (a key, coming back to a page) is not. */
  scrolled(scroller: object, offset: number) {
    let motion = this.motions.get(scroller);
    if (!motion) this.motions.set(scroller, motion = new ListMotion());
    if (motion.isAt(offset)) return;
    const now = this.clock.now(), continues = motion.continues(now) && now - this.keyedAt >= KEY_DELAY;
    const fast = motion.moved(offset, now);
    if (!continues) return;
    this.moving = true; this.fast = fast;
    this.clock.cancel(this.rest);
    this.rest = this.clock.later(() => { this.moving = this.fast = false; this.schedule(); }, REST_DELAY);
    this.schedule();
  }

  /** The keyboard walks from row to row: whatever is waiting is built now. */
  keyed() {
    this.keyedAt = this.clock.now();
    this.clock.cancel(this.rest);
    this.moving = this.fast = false;
    const waiting = [...this.queue]; this.queue.clear();
    if (waiting.length) this.apply(() => { for (const work of waiting) work(); });
  }

  /** Runs `work` when its turn comes. Returns how to give it up: an item that left has nothing to build. */
  enqueue(work: () => void): () => void {
    this.queue.add(work); this.schedule();
    return () => { this.queue.delete(work); };
  }

  private schedule() {
    if (this.scheduled || this.fast || !this.queue.size) return;
    this.scheduled = true;
    this.clock.frame(() => { this.scheduled = false; this.step(); });
  }
  private step() {
    if (this.fast) return;
    const start = this.clock.now(), budget = this.moving ? MOVING_BUDGET : REST_BUDGET;
    for (const work of this.queue) {
      this.queue.delete(work);
      this.apply(work);
      if (this.clock.now() - start > budget) break;
    }
    this.schedule();
  }
}

export const hydration = new Hydration();

if (typeof window !== 'undefined') {
  window.addEventListener('scroll', event => {
    const target = event.target;
    if (target instanceof Element) hydration.scrolled(target, target.scrollTop + Math.abs(target.scrollLeft));
    else hydration.scrolled(window, window.scrollY);
  }, { capture: true, passive: true });
  window.addEventListener('keydown', () => hydration.keyed(), { capture: true, passive: true });
}
