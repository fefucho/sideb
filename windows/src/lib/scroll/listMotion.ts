/** Same thresholds as Mac (`ScrollMotion`): faster than ~50 rows per second nobody reads a title. */
export const FAST_SPEED = 3000, READABLE_SPEED = 2000, REST_DELAY = 80;

/** Tells whether a list is being scrolled too fast to read. Time and offset come from the caller. */
export class ListMotion {
  fast = false;
  private speed = 0;
  private last: { offset: number; time: number } | null = null;

  /** Whether this position follows the previous one closely enough to be a scroll and not a lone jump. */
  continues(time: number): boolean { return this.last !== null && time - this.last.time < REST_DELAY; }
  isAt(offset: number): boolean { return this.last !== null && Math.abs(offset - this.last.offset) < 0.5; }
  moved(offset: number, time: number): boolean {
    const last = this.last; this.last = { offset, time };
    if (!last || time - last.time >= REST_DELAY) { this.speed = 0; return this.fast = false; }
    const current = Math.abs(offset - last.offset) * 1000 / Math.max(time - last.time, 4);
    this.speed = this.speed * 0.7 + current * 0.3;
    return this.fast = this.speed > (this.fast ? READABLE_SPEED : FAST_SPEED);
  }
  rest() { this.speed = 0; this.fast = false; }
}
