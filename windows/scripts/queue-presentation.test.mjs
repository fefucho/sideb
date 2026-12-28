import assert from 'node:assert/strict';
import { test } from 'node:test';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { readFile, writeFile, mkdir, access } from 'node:fs/promises';
import path from 'node:path';
import { createHash } from 'node:crypto';
import { compile } from 'svelte/compiler';
import ts from 'typescript';
import { render } from 'svelte/server';

// Render the real components, including their conditional controls and shared variants.
const root = fileURLToPath(new URL('../', import.meta.url));
const cache = path.join(root, '.cache/queue-presentation-test');
await mkdir(cache, { recursive: true });
const modules = new Map();
async function compiledModule(filename) {
  if (modules.has(filename)) return modules.get(filename);
  const outputPath = path.join(cache, `${createHash('sha256').update(filename).digest('hex')}.mjs`);
  const outputUrl = pathToFileURL(outputPath).href;
  modules.set(filename, outputUrl);
  const source = await readFile(filename, 'utf8');
  let code = filename.endsWith('.svelte') ? compile(source, { filename, generate: 'server' }).js.code
    : filename.endsWith('.json') ? `export default ${source};`
    : ts.transpileModule(source, { compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.ESNext } }).outputText;
  for (const match of [...code.matchAll(/\bfrom\s+(['"])([^'"]+)\1/g)]) {
    const specifier = match[2];
    if (!specifier.startsWith('.') && !specifier.startsWith('$lib/')) continue;
    const base = specifier.startsWith('$lib/') ? path.join(root, 'src/lib', specifier.slice(5)) : path.resolve(path.dirname(filename), specifier);
    let resolved;
    for (const candidate of [base, `${base}.ts`, path.join(base, 'index.ts')]) {
      try { await access(candidate); if (path.extname(candidate)) { resolved = candidate; break; } } catch { /* next extension */ }
    }
    assert.ok(resolved, `Resolve ${specifier} from ${filename}`);
    code = code.replace(match[0], `from '${await compiledModule(resolved)}'`);
  }
  await writeFile(outputPath, code);
  return outputUrl;
}
async function component(relative) { return (await import(await compiledModule(path.join(root, relative)))).default; }
const QueuePanel = await component('src/lib/components/fullscreen/QueuePanel.svelte');
const TrackArtwork = await component('src/lib/components/common/TrackArtwork.svelte');
const TrackActivity = await component('src/lib/components/common/TrackActivity.svelte');

const entry = (entryId, title = 'Canción repetida') => ({
  entryId, videoId: 'same-video', title, artists: 'Artista', artistId: 'artist', artistRuns: [],
  album: 'Álbum', albumId: 'album', thumbnail: null, duration: 255,
});
function playback(items = [entry('first'), entry('duplicate')]) {
  return { queue: { items, currentIndex: 0, source: { kind: 'album', id: 'album', title: 'Álbum' }, radio: null },
    currentTrack: items[0] ?? null, isPlaying: true, isLoading: false, position: 0, duration: 255 };
}
const noop = () => {};
function panel(overrides = {}) {
  return render(QueuePanel, { props: { playback: playback(), loggedIn: true,
    onSelectQueue: noop, onMoveQueue: noop, onToggleLike: noop, onDislike: noop,
    onQueueContextMenu: noop, onOpenArtist: noop, onOpenAlbum: noop, ...overrides } }).body;
}
function buttonClasses(html) {
  return [...html.matchAll(/<button\b[^>]*class="([^"]+)"/g)].map(match => match[1].split(/\s+/)[0]);
}

test('hydrating older likes never disables unrelated queue hearts', () => {
  const html=panel({likesLoading:true,likedIds:new Set(),pendingIds:new Set()});
  const hearts=[...html.matchAll(/<button\b[^>]*class="queue-action like-action[^>]*>/g)].map(match=>match[0]);
  assert.equal(hearts.length,2);
  assert.ok(hearts.every(button=>!button.includes('disabled')));
});

test('only the individual pending like is disabled and its selected heart remains visible', () => {
  const html=panel({playback:playback([entry('first'),{...entry('other'),videoId:'other-video'}]),likesLoading:true,likedIds:new Set(['same-video']),pendingIds:new Set(['same-video'])});
  const hearts=[...html.matchAll(/<button\b[^>]*class="queue-action like-action[^>]*>/g)].map(match=>match[0]);
  assert.equal(hearts.length,2);assert.match(hearts[0],/disabled/);assert.match(hearts[0],/aria-pressed="true"/);
  assert.doesNotMatch(hearts[1],/disabled/);
});

test('queue renders controls in visual and keyboard DOM order for distinct duplicate occurrences', () => {
  const html = panel();
  assert.deepEqual(buttonClasses(html), [
    'queue-select', 'track-artwork', 'queue-action', 'reorder-handle', 'queue-action',
    'queue-select', 'track-artwork', 'queue-action', 'reorder-handle', 'queue-action',
  ]);
  const first = html.slice(html.indexOf('data-entry-id="first"'), html.indexOf('data-entry-id="duplicate"'));
  assert.ok(!html.includes('row-menu'));
  // The heart closes the row, after the duration, as in every other list (CON-08).
  const [dislike, timing, like] = ['queue-action dislike-action', 'queue-timing', 'queue-action like-action'].map(name => first.indexOf(name));
  assert.ok(timing > 0 && timing < dislike && dislike < like);
  assert.ok(first.includes('aria-current="true"'));
  assert.ok(!html.includes('play-control'));
  assert.ok(!/<button\b[^>]*>(?:(?!<\/button>).)*<button\b/s.test(html), 'all artist and playback controls are siblings');
  assert.ok(html.includes('role="link"'), 'artist remains independently keyboard accessible');
  assert.ok(html.includes('speaker'));
  assert.ok(html.includes('4:15'));
});

test('guest and optional callbacks preserve the available controls without inventing votes', () => {
  const html = panel({ loggedIn: false });
  assert.ok(!html.includes(' like-action'));
  assert.ok(html.includes('dislike-action'));
  assert.ok(!html.includes('row-menu'));
  const minimal = panel({ loggedIn: false, onDislike: undefined, onQueueContextMenu: undefined });
  assert.ok(!minimal.includes('dislike-action'));
  assert.ok(!minimal.includes('row-menu'));
  assert.equal(buttonClasses(minimal).filter(name => name === 'reorder-handle').length, 2);
});

test('empty panel omits redundant context but retains source and radio errors and retry controls', () => {
  const empty = playback([]);
  const html = panel({ playback: empty });
  assert.ok(html.includes('empty-panel'));
  assert.ok(!html.includes('queue-heading'));
  empty.sourceLoad = { error: 'Error fuente', loading: false, hasMore: true, loadedCount: 0, canRetry: true };
  empty.queue.radio = { error: 'Error radio', loading: false, canRetry: true };
  const errors = panel({ playback: empty, onRetrySource: noop, onRetryRadio: noop });
  assert.ok(errors.includes('Error fuente') && errors.includes('Error radio'));
  assert.equal((errors.match(/role="alert"/g) ?? []).length, 2);
  assert.equal((errors.match(/>Reintentar<\/button>/g) ?? []).length, 2);
  assert.ok(errors.includes('empty-panel'));
});

test('pending playback and likes retain disabled controls and accessible loading without overlay', () => {
  const state = playback(); state.isLoading = true;
  const html = panel({ playback: state, pendingIds: new Set(['same-video']) });
  const buttons = [...html.matchAll(/<button\b[^>]*>/g)].map(match => match[0]);
  assert.ok(buttons.find(button => button.includes('track-artwork')).includes('aria-busy="true"'));
  assert.ok(buttons.filter(button => button.includes('like-action')).every(button => button.includes('disabled')));
  assert.ok(buttons.filter(button => button.includes('dislike-action')).every(button => button.includes('disabled')));
  assert.ok(!html.includes('play-control'));
  assert.ok(!/<button\b[^>]*>(?:(?!<\/button>).)*<button\b/s.test(html), 'all artist and playback controls are siblings');
  assert.ok(html.includes('role="link"'), 'artist remains independently keyboard accessible');
});

test('queue variants are opt-in and preserve the default shared artwork and activity presentation', () => {
  const props = { title: 'Título', thumbnail: null, active: true, playing: true, onPlay: noop };
  assert.ok(render(TrackArtwork, { props }).body.includes('play-control'));
  assert.ok(!render(TrackArtwork, { props: { ...props, showPlayOverlay: false } }).body.includes('play-control'));
  assert.ok(render(TrackActivity, { props: { active: true, playing: true } }).body.includes('bars'));
  const queue = render(TrackActivity, { props: { active: true, playing: false, presentation: 'queue' } }).body;
  assert.ok(queue.includes('speaker'));
  assert.ok(!queue.includes('bars'));
});

test('context heading keeps independent loading messages, partial count and localized origin title', () => {
  const state = playback();
  state.sourceLoad = { loading: true, hasMore: true, loadedCount: 2 };
  state.queue.radio = { loading: true };
  const html = panel({ playback: state });
  assert.ok(html.includes('context-loading'));
  assert.equal((html.match(/role="status"/g) ?? []).length, 2);
  assert.ok(html.includes('Álbum: Álbum'));
  assert.ok(html.includes('2 canciones'));
});

test('a queue left behind by a finished Jam reads as the ordinary queue', () => {
  const state = playback();
  state.queue.source = { kind: 'jam', id: null, title: 'Spotify Jam' };
  const html = panel({ playback: state });
  assert.ok(!html.includes('Spotify Jam'));
  assert.ok(html.includes('Cola de reproducción'));
});

test('continuous queue renders two headers, earlier tracks and one compact proposal action', () => {
  const state = playback([entry('previous'), entry('now'), entry('next')]);
  state.queue.currentIndex = 1;
  state.queue.recommendations = [entry('suggestion')];
  const html = panel({ playback: state, onRecommendationAction: noop });
  assert.doesNotMatch(html, /Anteriores|previous-toggle|aria-expanded/);
  assert.ok(html.indexOf('data-entry-id="previous"') < html.indexOf('data-entry-id="now"'));
  assert.match(html, /Ahora/);
  assert.doesNotMatch(html, /A continuación/);
  assert.match(html, /Recomendaciones/);
  const proposed = html.slice(html.indexOf('data-entry-id="suggestion"'));
  assert.doesNotMatch(proposed, /Play next|Reproducir después/);
  assert.match(proposed, /Add to end|Agregar al final/);
  assert.doesNotMatch(proposed, /Dismiss suggestion|Quitar propuesta/);
  assert.equal((proposed.match(/class="proposal-action[^"]*"/g) ?? []).length, 1);
  assert.doesNotMatch(proposed, /reorder-handle/);
});

test('large previous prefix opens near current and keeps the mounted rows bounded', () => {
  const items = Array.from({ length: 10002 }, (_, index) => entry(`history-${index}`));
  const state = playback(items);
  state.queue.currentIndex = 10000;
  const html = panel({ playback: state });
  assert.doesNotMatch(html, /previous-toggle|aria-expanded/);
  assert.match(html, /data-entry-id="history-10000"/);
  assert.doesNotMatch(html, /data-entry-id="history-0"/);
  assert.ok((html.match(/class="queue-row track-row/g) ?? []).length < 30);
});
