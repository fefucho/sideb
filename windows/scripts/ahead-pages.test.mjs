import { readFile } from 'node:fs/promises';
import assert from 'node:assert/strict';
import { test } from 'node:test';
import ts from 'typescript';
import { aheadPagesUrl, resolveAheadPagesImport } from './helpers/ahead-pages-module.mjs';

const load = async path => {
  const source = await readFile(new URL(path, import.meta.url), 'utf8');
  const code = ts.transpileModule(source, { compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.ESNext } }).outputText;
  return import(`data:text/javascript;base64,${Buffer.from(resolveAheadPagesImport(code)).toString('base64')}`);
};
const { insertAheadPage, trackTail, locateTail, findRun } = await import(aheadPagesUrl);
const { ListMotion } = await load('../src/lib/scroll/listMotion.ts');
const { readyRange } = await load('../src/lib/components/common/trackList.ts');
const { AccountController } = await load('../src/lib/account/controller.ts');
const songs = (start, end) => Array.from({ length: end - start }, (_, index) => ({ videoId: `song-${start + index}`, title: `Song ${start + index}`, artists: 'Artist', album: null, duration: null }));
const shape = spans => spans.map(span => [span.items ? span.items[0].videoId : null, span.count]);

test('pages read out of order keep every song in its place and never overlap', () => {
  let pages = [];
  for (const [start, next] of [[500, 600], [550, 650], [460, 560]]) pages = insertAheadPage(pages, { start, next, items: songs(start, next) });
  const tail = trackTail(pages, 100, 1000);
  assert.deepEqual(shape(tail), [[null, 360], ['song-460', 40], ['song-500', 100], ['song-600', 50], [null, 350]]);
  assert.equal(locateTail(tail, 410).span.items[locateTail(tail, 410).offset].videoId, 'song-510');
  assert.deepEqual([locateTail(tail, 899).span.items, locateTail(tail, 899).span.row], [null, 650]);
  assert.equal(locateTail(tail, 900), null); assert.equal(locateTail(tail, -1), null);
  assert.deepEqual(shape(trackTail(pages, 520, 650)), [['song-520', 80], ['song-600', 50]], 'reaching a page from the start repeats no song');
  const short = insertAheadPage([], { start: 200, next: 300, items: songs(0, 97) });
  assert.deepEqual(trackTail(short, 100, 400).map(span => span.count), [100, 97, 100], 'unavailable songs shrink the list instead of moving the rest');
});

test('a run of songs is found near where it was seen, even when the playlist repeats it', () => {
  const run = songs(0, 10), repeated = [...run, ...songs(50, 60), ...run, ...songs(60, 70), ...run];
  assert.deepEqual([0, 23, 400].map(hint => findRun(repeated, run, hint)), [0, 20, 40]);
  assert.equal(findRun(repeated, songs(5, 12), 5), -1); assert.equal(findRun(repeated, [], 0), -1);
});

test('fast scrolling keeps drawn rows only; slowing down or resting draws the rest', () => {
  const motion = new ListMotion(); let time = 0, offset = 0;
  const scroll = (speed, frames) => { for (let frame = 0; frame < frames; frame++) { time += 1000 / 60; offset += speed / 60; motion.moved(offset, time); } return motion.fast; };
  assert.equal(scroll(1500, 40), false); assert.equal(scroll(9000, 40), true); assert.equal(scroll(2500, 40), true, 'no flicker between both thresholds'); assert.equal(scroll(1500, 40), false);
  scroll(9000, 40); motion.rest(); assert.equal(motion.fast, false);
  time += 1000; assert.equal(motion.moved(offset + 90000, time), false, 'one isolated jump is not fast scrolling');
  assert.deepEqual(readyRange([100, 130], [90, 120], true), [100, 120]); assert.deepEqual(readyRange([500, 530], [90, 120], true), [500, 500]); assert.deepEqual(readyRange([500, 530], [90, 120], false), [500, 530]);
});

function remote(total) {
  const all = songs(0, total), calls = [];
  const rpc = async (command, args) => {
    calls.push(command === 'get_playlist_page_at' ? `page@${args.row}` : command);
    if (command === 'get_playlist') return { id: 'VLp', title: 'P', items: all.slice(0, 100), continuation: 'rest', trackCount: total, nextRow: 100, inLibrary: false, owned: false };
    if (command === 'get_playlist_page_at') return { items: all.slice(args.row, args.row + 100), continuation: null, nextRow: args.row + 100 < total ? args.row + 100 : null };
    if (command === 'get_playlist_continuation') return { items: all.slice(100, 200), continuation: 'after', nextRow: 200 };
    if (command === 'get_playlist_rest') return { items: all.slice(args.token === 'after' ? 200 : 100), continuation: null };
  };
  return { all, calls, rpc };
}

test('jumping far reads only the page on screen, and playing uses the whole playlist', async () => {
  const { all, calls, rpc } = remote(2000); let data;
  const account = new AccountController(rpc, next => { data = next; });
  await account.openPlaylist('VLp');
  assert.deepEqual(shape(data.playlistTail), [[null, 1900]]); assert.deepEqual(calls, ['get_playlist']);
  await account.loadVisiblePlaylist(1200, 1216); await account.loadVisiblePlaylist(1200, 1216); await account.loadVisiblePlaylist(20, 36);
  assert.deepEqual(calls, ['get_playlist', 'page@1180']);
  assert.deepEqual(shape(data.playlistTail), [[null, 1080], ['song-1180', 100], [null, 720]]); assert.equal(data.playlist.items.length, 100);
  await account.loadVisiblePlaylist(95, 111);
  assert.equal(calls.at(-1), 'get_playlist_continuation'); assert.equal(data.playlist.items.length, 200); assert.equal(data.playlistTail[0].count, 980);
  const queue = await account.resolvePlaylistTracks('VLp');
  assert.deepEqual(queue.map(song => song.videoId), all.map(song => song.videoId)); assert.equal(calls.filter(call => call === 'get_playlist_rest').length, 1);
  const before = calls.length; await account.loadVisiblePlaylist(600, 616);
  assert.equal(calls.length, before, 'the list already read for the queue is reused'); assert.equal(data.playlist.items.length, 2000); assert.deepEqual(data.playlistTail, []);
});

test('a page that arrives after leaving the playlist is dropped, and a failed one can be asked again', async () => {
  const { calls, rpc } = remote(2000); let data, release, fail = false;
  const account = new AccountController(async (command, args) => {
    if (command === 'get_playlist_page_at' && fail) { calls.push('failed'); throw new Error('Connection'); }
    if (command === 'get_playlist_page_at') await new Promise(resolve => { release = resolve; });
    return rpc(command, args);
  }, next => { data = next; });
  await account.openPlaylist('VLp'); const late = account.loadVisiblePlaylist(1200, 1216);
  await account.openPlaylist('VLp'); release(); await late;
  assert.deepEqual(shape(data.playlistTail), [[null, 1900]]);
  fail = true; account.retryDelay = 5; await account.loadVisiblePlaylist(1200, 1216); await account.loadVisiblePlaylist(1200, 1216);
  assert.equal(calls.filter(call => call === 'failed').length, 1, 'a failing connection is not hammered'); assert.equal(data.playlistError, null);
  while (calls.filter(call => call === 'failed').length < 2) await new Promise(resolve => setTimeout(resolve, 5));
  fail = false; release = null; while (!release) await new Promise(resolve => setTimeout(resolve, 5));
  release(); while (data.playlistTail.length < 3) await new Promise(resolve => setTimeout(resolve, 5));
  assert.deepEqual(shape(data.playlistTail), [[null, 1080], ['song-1180', 100], [null, 720]]);
});

test('pages with unavailable songs neither repeat nor lose any, whatever order they arrive in', () => {
  const page = (start, end) => songs(start, end).filter(song => !['song-105', 'song-150', 'song-250'].includes(song.videoId));
  const shown = (pages, row, last) => trackTail(pages, row, 400, last).flatMap(span => span.items ? span.items.map(song => song.videoId) : ['hole']);
  const expected = (start, end) => [...page(start, end).map(song => song.videoId), 'hole'];
  for (const order of [[100, 160, 230], [230, 160, 100], [160, 100, 230], [230, 100, 160]]) {
    let pages = [];
    for (const start of order) pages = insertAheadPage(pages, { start, next: start + 100, items: page(start, start + 100) });
    assert.deepEqual(shown(pages, 100), expected(100, 330), String(order));
    assert.deepEqual(shown(pages, 200, page(100, 200).at(-1)), expected(200, 330), String(order));
  }
  let pages = insertAheadPage([], { start: 100, next: 200, items: songs(100, 200) });
  pages = insertAheadPage(pages, { start: 202, next: 302, items: songs(202, 302) });
  pages = insertAheadPage(pages, { start: 200, next: 300, items: songs(202, 300) });
  assert.deepEqual(shape(trackTail(pages, 100, 302)), [['song-100', 100], ['song-202', 100]], 'a gap of unavailable songs is not requested forever');
});

test('stopping far away loads even with old requests on the way', async () => {
  const { calls, rpc } = remote(3000); let data; const held = [];
  const account = new AccountController(async (command, args) => {
    if (command === 'get_playlist_page_at') { const page = rpc(command, args); await new Promise(resolve => held.push(resolve)); return page; }
    return rpc(command, args);
  }, next => { data = next; });
  await account.openPlaylist('VLp');
  const waiting = [400, 800, 1200, 2500].map(row => account.loadVisiblePlaylist(row, row + 16));
  assert.equal(calls.at(-1), 'page@2480'); held.forEach(release => release()); await Promise.all(waiting);
  assert.equal(calls.length, 5); assert.ok(data.playlistTail.some(span => span.items?.[0].videoId === 'song-2480'));
});
