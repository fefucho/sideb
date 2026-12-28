import { readFile } from 'node:fs/promises';
import assert from 'node:assert/strict';
import { test } from 'node:test';
import ts from 'typescript';

const source = await readFile(new URL('../src/lib/player/lyric-scroll.ts', import.meta.url), 'utf8');
const output = ts.transpileModule(source, { compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.ESNext } }).outputText;
const { LyricScroller } = await import(`data:text/javascript;base64,${Buffer.from(output).toString('base64')}`);

function frames() {
  let id = 0;
  const pending = new Map();
  return {
    request(callback) { pending.set(++id, callback); return id; },
    cancel(frame) { pending.delete(frame); },
    advance(time) { const callbacks = [...pending.values()]; pending.clear(); for (const callback of callbacks) callback(time); },
    get callbacks() { return [...pending.values()]; },
  };
}
const container = () => ({ scrollTop: 0, scrollHeight: 2000, clientHeight: 400 });

test('lyric follow takes the Mac response time, moves monotonically and stops at the exact target', () => {
  const clock = frames(); const element = container(); const scroller = new LyricScroller(clock);
  scroller.center(element, 300, true);
  clock.advance(0); clock.advance(100);
  assert.ok(element.scrollTop > 0 && element.scrollTop < 150);
  let previous = element.scrollTop;
  for (const time of [200, 325, 500, 649]) {
    clock.advance(time);
    assert.ok(element.scrollTop >= previous && element.scrollTop < 300);
    previous = element.scrollTop;
  }
  clock.advance(650);
  assert.equal(element.scrollTop, 300);
  assert.equal(clock.callbacks.length, 0);
});

test('manual input or teardown cancels following and a newer target starts at the visible position', () => {
  const clock = frames(); const element = container(); const scroller = new LyricScroller(clock);
  scroller.center(element, 800, true);
  clock.advance(0); clock.advance(100);
  const abandoned = clock.callbacks[0];
  scroller.cancel(); element.scrollTop = 80;
  abandoned(500); clock.advance(650);
  assert.equal(element.scrollTop, 80);
  scroller.center(element, 400, true);
  clock.advance(1000);
  assert.equal(element.scrollTop, 80);
  scroller.center(element, 200, true);
  clock.advance(1200); clock.advance(1850);
  assert.equal(element.scrollTop, 200);
});

test('initial placement and reduced motion jump directly within natural scroll bounds', () => {
  const clock = frames(); const element = container(); const scroller = new LyricScroller(clock);
  scroller.center(element, 500, true); clock.advance(0);
  scroller.center(element, 9999, false);
  assert.equal(element.scrollTop, 1600);
  assert.equal(clock.callbacks.length, 0);
  scroller.center(element, -20, false);
  assert.equal(element.scrollTop, 0);
});

const { LYRIC_ANCHOR, fitLyricSize, lyricFade, SCROLL_LOOKAHEAD_MS, lyricScrollTarget, lyricEdges, withLookahead } = await import(`data:text/javascript;base64,${Buffer.from(output).toString('base64')}`);

test('the followed row rests in the upper third and edge padding lets first and last rows reach it', () => {
  assert.equal(LYRIC_ANCHOR, 0.28);
  // Row centre (rowTop 700 + 20) lands at 28% of a 400px viewport (112px) below the container top (100).
  assert.equal(lyricScrollTarget(50, 700, 100, 400, 40), 50 + 700 - 100 - 112 + 20);
  // A wrapped row taller than the anchor keeps its first line below the top fade instead of losing it.
  assert.equal(lyricScrollTarget(0, 500, 0, 200, 160, LYRIC_ANCHOR, 20), 500 - 20);
  assert.equal(lyricScrollTarget(0, 0, 0, 400, 40, 0.5), -180);
  assert.deepEqual(lyricEdges(400, true), { start: 400 * LYRIC_ANCHOR, end: 400 * (1 - LYRIC_ANCHOR) });
  assert.deepEqual(lyricEdges(400, false), { start: 12, end: 12 });
  assert.deepEqual(lyricEdges(0, true), { start: 12, end: 12 });
});

test('the chosen lyric size is a ceiling that small panels lower and large ones never raise', () => {
  const lateral = fitLyricSize(36, 340, 420), small = fitLyricSize(36, 420, 420);
  assert.ok(lateral >= 20 && lateral <= 28, String(lateral)); assert.ok(small >= 26 && small <= 28, String(small));
  assert.equal(fitLyricSize(36, 700, 800), 36);
  assert.equal(fitLyricSize(22, 1200, 1200), 22, 'a small preference is respected');
  assert.equal(fitLyricSize(36, 0, 0), 36, 'unmeasured panels keep the preference');
  assert.equal(fitLyricSize(16, 200, 100), 16, 'the floor never raises a smaller preference');
  const fade = lyricFade(200); assert.ok(fade.top + fade.bottom + fade.gap < 100);
});

test('scroll anticipation adds sorted wake-ups ahead of events without touching exact boundaries', () => {
  assert.equal(SCROLL_LOOKAHEAD_MS, 320);
  const exact = [0, 1000, 5000];
  assert.deepEqual(withLookahead(exact, [1000, 5000, 100], 320), [0, 680, 1000, 4680, 5000]);
  assert.deepEqual(exact, [0, 1000, 5000]);
  assert.equal(withLookahead(exact, [1000], 0), exact);
  assert.equal(withLookahead(exact, [], 320), exact);
  assert.deepEqual(withLookahead([], [320, NaN], 320), [0]);
});
