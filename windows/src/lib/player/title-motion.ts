/** One interactive title or credit line, moved by the compositor. No playback or per-frame state.
 * It moves once per song and once more each time the pointer enters; paused playback leaves it still at its start (LAT-06).
 * `selector` picks the moving child of the viewport (default: the featured-title text, `.title-parts`). */
export interface TitleMotionOptions { enabled: boolean; key: string; paused?: boolean; selector?: string; /** Playback state (default true). */ playing?: boolean }
export const TITLE_MOTION = { wait: 4000, hoverWait: 350, hold: 1800, back: 700, speed: 24, minTravel: 2500, /** Right fade of `data-title-overflow`: the end of the text stops clear of it. */ fade: 16 } as const;
export function titleMotion(viewport: HTMLElement, initial: TitleMotionOptions) {
  const found = viewport.querySelector<HTMLElement>(initial.selector ?? '.title-parts');
  // Older embedded engines and non-layout renderers retain the static accessible title.
  if (!found || typeof ResizeObserver === 'undefined' || typeof IntersectionObserver === 'undefined' || !found.animate) {
    return { update(_options: TitleMotionOptions) {}, destroy() {} };
  }
  const content: HTMLElement = found;
  let options = initial, animation: Animation | undefined, geometry = '', destroyed = false;
  let focused = false, visible = true, foreground = document.hasFocus();
  let distance = 0, travel = 0, wait = 0, passed = false;
  const reduced = window.matchMedia('(prefers-reduced-motion: reduce)');
  const playing = () => options.playing !== false;
  function sync() {
    if (!animation) return;
    if (focused || options.paused || !visible || !foreground || document.hidden || reduced.matches) animation.pause();
    else animation.play();
  }
  function stop() { animation?.cancel(); animation = undefined; }
  /** Pausing the song mid-way brings the text back softly instead of making it jump. */
  function settle() {
    const from = animation ? window.getComputedStyle(content).transform : 'none';
    stop();
    if (from && from !== 'none') content.animate([{ transform: from }, { transform: 'translateX(0)' }], { duration: 400, easing: 'ease-out' });
  }
  /** Wait, travel at constant speed, hold the end and return to the start, where it stays. */
  function pass(delay: number) {
    stop();
    if (!distance) return;
    wait = delay; travel = Math.max(TITLE_MOTION.minTravel, distance / TITLE_MOTION.speed * 1000);
    const { hold, back } = TITLE_MOTION, duration = wait + travel + hold + back, end = `translateX(-${distance}px)`;
    const run = content.animate([
      { transform: 'translateX(0)', offset: 0 },
      { transform: 'translateX(0)', offset: wait / duration },
      { transform: end, offset: (wait + travel) / duration },
      { transform: end, offset: (wait + travel + hold) / duration, easing: 'ease-in-out' },
      { transform: 'translateX(0)', offset: 1 }
    ], { duration, iterations: 1, easing: 'linear' });
    animation = run;
    run.onfinish = () => { passed = true; if (animation === run) animation = undefined; };
    sync();
  }
  function measure(reset = false) {
    if (destroyed) return;
    // The viewport may carry a left padding where the text fades on its way out; it is not room for the text.
    const width = viewport.clientWidth - (parseFloat(window.getComputedStyle(viewport).paddingLeft) || 0), full = content.scrollWidth;
    const next = `${options.enabled}:${options.key}:${width}:${full}:${reduced.matches}`;
    if (!reset && next === geometry) return;
    geometry = next; passed = false;
    stop();
    viewport.scrollLeft = 0;
    const overflows = options.enabled && !reduced.matches && width > 0 && full - width > 1;
    distance = overflows ? full - width + TITLE_MOTION.fade : 0;
    viewport.toggleAttribute('data-title-overflow', overflows);
    if (playing()) pass(TITLE_MOTION.wait);
  }
  function enter() {
    // Already travelling: let it finish. Still waiting (or resting): go now.
    if (animation && Number(animation.currentTime ?? 0) >= wait) return;
    pass(TITLE_MOTION.hoverWait);
  }
  function focus(event: FocusEvent) {
    focused = true; sync();
    const target = event.target;
    if (!(target instanceof HTMLElement) || !content.contains(target)) return;
    // Reveal a clipped keyboard target locally; never scroll the app shell.
    viewport.scrollLeft = 0;
    const box = target.getBoundingClientRect(), clip = viewport.getBoundingClientRect();
    if (box.left >= clip.left && box.right <= clip.right) return;
    const start = box.left - content.getBoundingClientRect().left;
    const offset = Math.min(distance, Math.max(0, start - Math.max(0, (clip.width - box.width) / 2)));
    if (!animation && distance) pass(TITLE_MOTION.hoverWait);
    if (animation) animation.currentTime = wait + offset / distance * travel;
    else viewport.scrollLeft = Math.max(0, start);
  }
  function blur(event: FocusEvent) { focused = event.relatedTarget instanceof Node && viewport.contains(event.relatedTarget); sync(); }
  function background() { foreground = false; sync(); }
  function foregrounded() { foreground = true; sync(); }
  function preference() { measure(true); }
  const resize = new ResizeObserver(() => measure());
  resize.observe(viewport); resize.observe(content);
  const intersection = new IntersectionObserver(entries => { visible = entries[0]?.isIntersecting ?? false; sync(); });
  intersection.observe(viewport);
  viewport.addEventListener('mouseenter', enter);
  viewport.addEventListener('focusin', focus); viewport.addEventListener('focusout', blur);
  window.addEventListener('blur', background); window.addEventListener('focus', foregrounded);
  document.addEventListener('visibilitychange', sync); reduced.addEventListener('change', preference);
  void document.fonts?.ready.then(() => measure());
  measure();
  return {
    update(next: TitleMotionOptions) {
      const was = playing(); options = next;
      measure();
      if (playing() !== was) { if (!playing()) settle(); else if (!passed && !animation) pass(TITLE_MOTION.wait); }
      sync();
    },
    destroy() {
      destroyed = true; stop(); viewport.removeAttribute('data-title-overflow'); resize.disconnect(); intersection.disconnect();
      viewport.removeEventListener('mouseenter', enter);
      viewport.removeEventListener('focusin', focus); viewport.removeEventListener('focusout', blur);
      window.removeEventListener('blur', background); window.removeEventListener('focus', foregrounded);
      document.removeEventListener('visibilitychange', sync); reduced.removeEventListener('change', preference);
    }
  };
}
