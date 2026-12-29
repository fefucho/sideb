import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import path from 'node:path';
import { test } from 'node:test';

const root = fileURLToPath(new URL('..', import.meta.url));

if (!process.execArgv.includes('--conditions=browser')) {
  test('the loading rule holds in mounted components', () => {
    const { NODE_TEST_CONTEXT, ...env } = process.env;
    const result = spawnSync(process.execPath, ['--conditions=browser', '--test', fileURLToPath(import.meta.url)], { encoding: 'utf8', env });
    assert.equal(result.status, 0, result.stdout + result.stderr);
  });

  test('every list of songs, cards or covers wraps its items in the shared piece', () => {
    const folder = path.join(root, 'src/lib/components');
    const files = readdirSync(folder, { recursive: true }).filter(name => name.endsWith('.svelte')).map(name => name.split(path.sep).join('/'));
    const source = name => readFileSync(path.join(folder, name), 'utf8').replace(/<style[\s\S]*$/, '');
    // Items that already wait for their turn on their own, wherever they are used.
    const hydrated = ['MediaCard', 'HomeCard', 'CompactSongCard', 'LibraryCollection', 'SearchRow', 'SidebarRecommendedTrack', 'RecommendedSongRow',
      'VirtualStack', 'VirtualCatalog', 'RecommendedViewport', 'SidebarArtistShelf', 'HomeShelf', 'ArtistShelf'];
    const allowed = {
      'common/TrackList.svelte': 'keeps its own ready range: a table row cannot be wrapped',
      'sidebar/Sidebar.svelte': 'content-visibility: light rows the browser skips while out of view',
      'jam/JamQueueList.svelte': 'content-visibility: light rows the browser skips while out of view',
      'playback-sidebar/SidebarUpcomingQueue.svelte': 'only the two or three rows that fit in the free height',
      'jam/JamVersionPicker.svelte': 'a handful of results', 'jam/JamPanel.svelte': 'people in the room', 'jam/JamAvatars.svelte': 'people in the room',
      'fullscreen/GeniusAnnotation.svelte': 'pictures of one note', 'fullscreen/GeniusPanel.svelte': 'text',
      'detail/PlaylistCreatorDialog.svelte': 'content-visibility: light rows the browser skips while out of view'
    };
    const escaped = [];
    for (const name of files) {
      const code = source(name);
      if (!code.includes('{#each') || allowed[name]) continue;
      const bodies = [...code.matchAll(/\{#each[\s\S]*?\{\/each\}/g)].map(match => match[0]).join('\n');
      if (!/<img|Artwork|FeaturedTrackTitle|ArtistCredits/.test(bodies)) continue;
      if (!bodies.includes('<Hydrated') && !hydrated.some(item => bodies.includes(`<${item}`))) escaped.push(name);
    }
    assert.deepEqual(escaped, []);
    for (const item of ['common/MediaCard', 'search/SearchRow', 'playback-sidebar/SidebarRecommendedTrack', 'fullscreen/RecommendedSongRow',
      'common/VirtualStack', 'explore/VirtualCatalog', 'fullscreen/RecommendedViewport', 'fullscreen/QueuePanel'])
      assert.match(source(`${item}.svelte`), /<Hydrated>/, item);
    for (const [name, reason] of Object.entries(allowed)) if (reason.startsWith('content-visibility'))
      assert.match(readFileSync(path.join(folder, name), 'utf8'), /content-visibility: ?auto/, name);
  });
} else {
  const { mountedSvelteEnvironment } = await import('./helpers/mount-svelte.mjs');
  const { moduleFor, mount, unmount, flushSync } = await mountedSvelteEnvironment('hydration-test');
  const load = async file => import(await moduleFor(path.join(root, file)));
  const { Hydration, hydration, MOVING_BUDGET } = await load('src/lib/scroll/hydration.ts');

  function bench() {
    let now = 1000; const frames = []; const timers = new Set();
    const clock = { now: () => now, frame: run => frames.push(run), later: (run, delay) => { const timer = { run, at: now + delay }; timers.add(timer); return timer; }, cancel: timer => timers.delete(timer) };
    const rule = new Hydration(clock, work => work());
    const frame = () => { for (const run of frames.splice(0)) run(); };
    const advance = ms => { now += ms; for (const timer of [...timers]) if (timer.at <= now) { timers.delete(timer); timer.run(); } };
    /** Scrolls at `speed` points per second for some frames. */
    let offset = 0;
    const scroll = (speed, count = 30, target = page) => { for (let i = 0; i < count; i++) { advance(1000 / 60); offset += speed / 60; rule.scrolled(target, offset); } };
    const page = {};
    return { rule, frame, advance, scroll, spend: ms => { now += ms; } };
  }

  test('fast builds nothing, slow builds what fits, rest builds the remainder', () => {
    const { rule, frame, advance, scroll, spend } = bench(); const built = [];
    scroll(12000); assert.equal(rule.fast, true);
    for (let i = 0; i < 20; i++) rule.enqueue(() => { built.push(i); spend(1); });
    frame(); frame(); assert.deepEqual(built, []);
    scroll(600, 20); assert.equal(rule.fast, false); assert.equal(rule.moving, true);
    frame(); assert.ok(built.length > 0 && built.length <= MOVING_BUDGET + 2, `${built.length} in one frame`);
    advance(100); assert.equal(rule.moving, false);
    for (let i = 0; i < 10; i++) frame();
    assert.deepEqual(built, [...Array(20).keys()]);
  });

  test('an item that leaves is never built and a lone jump is not scrolling', () => {
    const { rule, frame, advance, scroll } = bench(); const page = {};
    scroll(12000); const built = []; const leave = rule.enqueue(() => built.push('a')); rule.enqueue(() => built.push('b')); leave();
    advance(100); frame(); assert.deepEqual(built, ['b']);
    rule.scrolled(page, 0); advance(500); rule.scrolled(page, 90000); rule.scrolled(page, 90000);
    assert.equal(rule.moving, false);
  });

  test('the keyboard finds its row built', () => {
    const { rule, scroll } = bench(); const built = [];
    scroll(12000); rule.enqueue(() => built.push('a'));
    rule.keyed(); assert.deepEqual(built, ['a']); assert.equal(rule.moving, false);
    scroll(12000, 3); assert.equal(rule.moving, false, 'the list follows the focus');
  });

  test('a card keeps an empty place while anything scrolls and is complete at once otherwise', async () => {
    const MediaCard = (await load('src/lib/components/common/MediaCard.svelte')).default;
    const card = { kind: 'album', id: 'MPRE', title: 'Afterlife', subtitle: 'Vandelux', thumbnail: 'https://lh3.googleusercontent.com/a=w60-h60', artistRuns: [] };
    const shown = () => { const target = document.createElement('div'); document.body.append(target); let app; flushSync(() => { app = mount(MediaCard, { target, props: { card }, intro: false }); }); return { target, app }; };
    const still = shown(); assert.ok(still.target.querySelector('img')); assert.match(still.target.textContent, /Afterlife/);
    // The detector hears any scroller of the page, vertical or horizontal, without registering it.
    for (const axis of ['scrollTop', 'scrollLeft']) {
      const list = document.createElement('div'); document.body.append(list);
      let position = 0; Object.defineProperty(list, axis, { configurable: true, get: () => position });
      const until = performance.now() + 120;
      while (performance.now() < until) { position += 400; list.dispatchEvent(new Event('scroll')); await new Promise(resolve => setTimeout(resolve, 8)); }
      assert.equal(hydration.fast, true, axis);
      const passing = shown();
      assert.ok(passing.target.querySelector('.art.place')); assert.equal(passing.target.querySelector('img'), null); assert.equal(passing.target.textContent.trim(), '');
      await new Promise(resolve => setTimeout(resolve, 200)); flushSync();
      assert.ok(passing.target.querySelector('img'), axis); assert.match(passing.target.textContent, /Afterlife/);
      await unmount(passing.app); list.remove();
    }
    await unmount(still.app);
  });
}
