import assert from 'node:assert/strict';
import { test } from 'node:test';
import { readFile, writeFile, mkdir } from 'node:fs/promises';
import { fileURLToPath, pathToFileURL } from 'node:url';
import path from 'node:path';
import ts from 'typescript';

// The presentation module re-exports the shared footer geometry, so both are compiled side by side.
const root = fileURLToPath(new URL('../', import.meta.url)), cache = path.join(root, '.cache/playback-presentation-test');
await mkdir(cache, { recursive: true });
const compile = async name => ts.transpileModule(await readFile(path.join(root, 'src/lib/player', name + '.ts'), 'utf8'), { compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.ESNext } }).outputText;
await writeFile(path.join(cache, 'sidebarLayout.mjs'), await compile('sidebarLayout'));
await writeFile(path.join(cache, 'playbackPresentation.mjs'), (await compile('playbackPresentation')).replace("'./sidebarLayout'", "'./sidebarLayout.mjs'"));
const P = await import(pathToFileURL(path.join(cache, 'playbackPresentation.mjs')).href);

const fresh = () => P.initialPresentation();

test('repeated open/close converges and never leaves two presentations active', () => {
  let state = fresh();
  for (let i = 0; i < 25; i++) {
    state = P.toggleSidebar(state);
    assert.equal(state.mode, i % 2 === 0 ? 'sidebar' : 'bar');
    const live = P.interactiveSurfaces(state.mode);
    assert.equal(live.sidebar, state.mode === 'sidebar');
    assert.equal(live.bar && live.sidebar, false, 'duplicated controls have a single interactive destination');
  }
  assert.equal(P.closeSidebar(P.closeSidebar(state)).mode, 'bar', 'closing is idempotent');
  assert.equal(P.presentSidebar(P.presentSidebar(fresh())).mode, 'sidebar', 'opening is idempotent');
});

test('trigger toggles; a different section retargets instead of closing', () => {
  let state = P.toggleSidebar(fresh(), 'queue');
  assert.deepEqual([state.mode, state.sidebarPanel], ['sidebar', 'queue']);
  state = P.toggleSidebar(state, 'lyrics');
  assert.deepEqual([state.mode, state.sidebarPanel], ['sidebar', 'lyrics']);
  state = P.toggleSidebar(state, 'lyrics');
  assert.equal(state.mode, 'bar');
  assert.equal(state.sidebarPanel, 'lyrics', 'the last section is remembered within the session');
  assert.equal(P.toggleSidebar(state).sidebarPanel, 'lyrics');
});

test('bar visibility and the single interactive surface cover every mode', () => {
  assert.deepEqual(P.interactiveSurfaces('bar'), { bar: true, sidebar: false });
  assert.deepEqual(P.interactiveSurfaces('sidebar'), { bar: false, sidebar: true });
  assert.deepEqual(P.interactiveSurfaces('fullscreen'), { bar: true, sidebar: false });
});

test('fullscreen returns to its origin: bar -> bar, sidebar -> sidebar keeping the section read there', () => {
  let state = P.setFullscreen(fresh(), true, 'lyrics');
  assert.deepEqual([state.mode, state.origin], ['fullscreen', 'bar']);
  assert.equal(P.setFullscreen(state, true).origin, 'bar', 'a second request does not rewrite the origin');
  assert.equal(P.setFullscreen(state, false, 'lyrics').mode, 'bar');

  state = P.presentSidebar(fresh(), 'artwork');
  state = P.setFullscreen(state, true, 'queue');
  assert.deepEqual([state.mode, state.origin], ['fullscreen', 'sidebar']);
  const back = P.setFullscreen(state, false, 'lyrics');
  assert.deepEqual([back.mode, back.sidebarPanel], ['sidebar', 'lyrics']);
  assert.equal(P.setFullscreen(P.setFullscreen(fresh(), true), false, 'related').mode, 'bar');
  assert.equal(P.setFullscreen(P.setFullscreen(P.presentSidebar(fresh()), true), false, 'related').sidebarPanel, 'artwork', 'related maps to Now Playing');
  assert.equal(P.setFullscreen(fresh(), false).mode, 'bar', 'collapsing while not fullscreen is a no-op');
});

test('opening the sidebar from fullscreen replaces it and the next fullscreen records the new origin', () => {
  let state = P.setFullscreen(fresh(), true);
  state = P.toggleSidebar(state);
  assert.equal(state.mode, 'sidebar');
  state = P.setFullscreen(state, true);
  assert.equal(state.origin, 'sidebar');
});

test('section mapping between fullscreen and lateral panels', () => {
  assert.equal(P.fullscreenPanelFor('lyrics', 'queue'), 'lyrics');
  assert.equal(P.fullscreenPanelFor('queue', 'lyrics'), 'queue');
  assert.equal(P.fullscreenPanelFor('artwork', 'related'), 'related', 'Now Playing leaves the fullscreen section as it was');
  assert.equal(P.selectSidebarPanel(fresh(), 'queue').sidebarPanel, 'queue');
  const same = fresh();
  assert.equal(P.selectSidebarPanel(same, 'artwork'), same);
});

test('the panel never covers the page: it always reserves its width and folds the navigation when the page would drop under 480 px', () => {
  assert.equal(P.contentReserve({ presented: false, width: 380 }), 0);
  assert.equal(P.contentReserve({ presented: true, width: 380 }), 380);
  const folds = (windowWidth, expandedReserve = 253, width = 380, mode = 'sidebar') => P.needsCompactNavigation({ mode, windowWidth, expandedReserve, width });
  assert.equal(folds(253 + 380 + 480), false);
  assert.equal(folds(253 + 380 + 479), true);
  assert.equal(folds(960, 253, 380, 'bar'), false, 'closing the panel undoes it');
  for (const windowWidth of [960, 1199, 1200]) assert.equal(folds(windowWidth, 253, 380, 'fullscreen'), false, 'fullscreen keeps the column as the user left it');
  // Minimum window (tauri minWidth 960) with the navigation in icons, docked or floating: 480 px or more stay for the page.
  for (const iconsReserve of [60, 72]) for (const preferred of [null, 340, 520]) {
    const width = P.effectiveSidebarWidth({ windowWidth: 960, iconsReserve, preferred });
    assert.ok(960 - iconsReserve - P.contentReserve({ presented: true, width }) >= 480, `${iconsReserve}/${preferred}: ${width}`);
  }
});

test('width: 380 by default, 420 in wide windows, 340-520 chosen; a narrow window only lowers what is shown', () => {
  assert.deepEqual([300, 340, 380, 520, 600, NaN].map(value => P.sidebarWidth(value)), [340, 340, 380, 520, 520, 380]);
  const shown = (windowWidth, preferred = null) => P.effectiveSidebarWidth({ windowWidth, iconsReserve: 60, preferred });
  assert.deepEqual([shown(1440), shown(1599), shown(1600), shown(2048)], [380, 380, 420, 420]);
  assert.equal(shown(1440, 500), 500);
  assert.equal(shown(1000, 500), 460, 'gives width before the page loses its 480 px');
  assert.equal(shown(700, 500), 340, 'never under its minimum');
});

test('panel leaves the Windows titlebar clear and the controls keep one height in the three tabs', () => {
  assert.equal(P.panelHeight(640, 32), 640 - 32, 'contents start below the caption strip of the window buttons');
  assert.equal(P.SIDEBAR.captionHeight, 32, 'the strip matches the 32 px native window buttons');
  for (const height of [596, 700, 800, 1000]) {
    const controls = P.footerHeight(height, 'artwork');
    assert.equal(P.footerHeight(height, 'lyrics'), controls + 64); assert.equal(P.footerHeight(height, 'queue'), controls + 64);
    assert.ok(P.footerHeight(height, 'lyrics') < height - P.SIDEBAR.headerHeight, `${height}: header and footer fit together`);
  }
});

test('bottom bar: centered with room for the outer trigger; narrow content only reserves the trigger side', () => {
  assert.equal(P.barWidth(2000), 820);
  assert.equal(P.barWidth(780), 620);
  assert.equal(P.barWidth(707), 607);
  assert.equal(P.barWidth(100), 0);
});

test('shared transition: endpoints exact, no overshoot, reversal starts from the current position', () => {
  assert.equal(P.dampedEase(0), 0);
  assert.equal(P.dampedEase(1), 1);
  let last = 0;
  for (let i = 1; i <= 100; i++) {
    const value = P.dampedEase(i / 100);
    assert.ok(value >= last && value <= 1, 'monotonic and never above 1');
    last = value;
  }
  assert.equal(P.retargetDuration(0, 1, false), 380);
  assert.equal(P.retargetDuration(1, 0, true), 160);
  const half = P.retargetDuration(0.5, 0, false);
  assert.equal(half, 190, 'a reversal from halfway only takes the remaining distance');
  assert.ok(P.retargetDuration(0.3, 0.3, false) >= 1);
});

test('bar and panel surfaces: start, middle and end of the same progress', () => {
  const bar0 = P.barSurface(0, false), bar1 = P.barSurface(1, false);
  assert.deepEqual(bar0, { opacity: 1, x: 0, y: 0, scale: 1 });
  assert.equal(bar1.opacity, 0);
  assert.equal(bar1.y, 20);
  assert.ok(Math.abs(bar1.scale - 0.97) < 1e-9);
  const panel0 = P.panelSurface(0, false), panel1 = P.panelSurface(1, false);
  assert.equal(panel0.opacity, 0);
  assert.equal(panel0.x, 32);
  assert.deepEqual(panel1, { opacity: 1, x: 0, y: 0, scale: 1 });
  const middle = P.panelSurface(0.5, false), barMiddle = P.barSurface(0.5, false);
  assert.ok(middle.opacity > 0 && barMiddle.opacity < 1, 'both movements overlap');
  assert.equal(P.surfaceTransform(panel1), 'none');
  assert.match(P.surfaceTransform(middle), /^translate3d\(/);
  // The functions are pure in progress, so reversal retraces the same states.
  assert.deepEqual(P.panelSurface(0.37, false), P.panelSurface(0.37, false));
});

test('Reduce Motion is a plain cross-fade: no translation or scale', () => {
  for (const p of [0, 0.25, 0.5, 0.9, 1]) {
    for (const style of [P.barSurface(p, true), P.panelSurface(p, true)]) {
      assert.equal(style.x, 0); assert.equal(style.y, 0); assert.equal(style.scale, 1);
      assert.equal(P.surfaceTransform(style), 'none');
    }
    assert.ok(Math.abs(P.barSurface(p, true).opacity + P.panelSurface(p, true).opacity - 1) < 1e-9);
  }
  assert.equal(P.barSurface(Number.NaN, false).opacity, 1, 'bad progress cannot hide the bar');
});

test('syncProgress retargets once per destination and reverses from the animated position', () => {
  const calls = [];
  const tween = { current: 0, target: 0, set(value, options) { calls.push([value, options.duration]); this.target = value; if (options.duration === 0) this.current = value; return Promise.resolve(); } };
  P.syncProgress(tween, 'bar', false);
  assert.deepEqual(calls, [], 'already at the bar: nothing to do');
  P.syncProgress(tween, 'sidebar', false);
  assert.deepEqual(calls, [[1, 380]]);
  P.syncProgress(tween, 'sidebar', false);
  P.syncProgress(tween, 'fullscreen', false); // fullscreen retires the lateral panel's progress too
  assert.equal(calls.length, 3, 'a repeated destination is ignored; leaving the sidebar retargets');
  tween.current = 0; tween.target = 1; calls.length = 0;
  tween.current = 0.4;
  P.syncProgress(tween, 'bar', false);
  assert.deepEqual(calls, [[0.4, 0], [0, 152]], 'freezes at 0.4 and travels only the remaining 40 percent');
  calls.length = 0; tween.current = 1; tween.target = 1;
  P.syncProgress(tween, 'bar', true);
  assert.deepEqual(calls, [[0, 160]], 'Reduce Motion uses the short fade');
});
