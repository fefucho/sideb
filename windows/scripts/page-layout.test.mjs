import { readFile } from 'node:fs/promises';
import assert from 'node:assert/strict';
import { test } from 'node:test';
import ts from 'typescript';
const load = async (file, replacements = {}) => {
  let source = ts.transpileModule(await readFile(new URL(`../src/lib/${file}.ts`, import.meta.url), 'utf8'), { compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.ESNext } }).outputText;
  for (const [path, ref] of Object.entries(replacements)) source = source.replaceAll(`'${path}'`, JSON.stringify(ref));
  return `data:text/javascript;base64,${Buffer.from(source).toString('base64')}`;
};
const { shelfCards, SHELF_GAP } = await import(await load('horizontal/shelf'));
const { libraryRow } = await import(await load('library/row'));
const { mosaicGrid, mosaicLayout, MOSAIC_GAP } = await import(await load('home/mosaic'));
const { SHELF, canPairFeatured, shelfRows, shelfHeight } = await import(await load('home/shelfMetrics', { '../horizontal/titleWidth': await load('horizontal/titleWidth') }));

test('shelves show whole cards that end at the page margin (BIB-09)', () => {
  for (let width = 380; width <= 2200; width += 13) {
    const { count, cardWidth } = shelfCards(width), used = count * cardWidth + SHELF_GAP * (count - 1);
    assert.ok(used <= width && width - used < count, `${width}: ${used}`);
    assert.ok(cardWidth >= 130 && cardWidth <= 250, `${width}: ${cardWidth}`);
  }
});

test('the mosaic ends above the playback bar at the supported window heights (INI-01)', () => {
  for (const height of [640, 720, 900, 1152]) {
    const { rows, cell } = mosaicGrid(height);
    assert.ok(cell >= 120 && cell <= 144);
    assert.ok(32 + 188 + rows * cell + MOSAIC_GAP * (rows - 1) <= height - 100, String(height));
  }
  assert.equal(mosaicGrid(640).rows, 2);
  assert.equal(mosaicGrid(720).rows, 3);
});

test('a two-row mosaic shows every song once without overlaps', () => {
  for (let count = 0; count <= 40; count++) for (const seed of [0, 7, 12345, 0xdeadbeef]) {
    const { cells, columns } = mosaicLayout(count, seed, 2), used = new Set();
    assert.deepEqual(cells.map(cell => cell.index), Array.from({ length: count }, (_, index) => index));
    for (const cell of cells) for (let row = cell.row; row < cell.row + cell.rows; row++) for (let column = cell.column; column < cell.column + cell.columns; column++) {
      assert.ok(row < 2 && column < columns);
      assert.ok(!used.has(`${row}:${column}`), `overlap ${count}/${seed}`);
      used.add(`${row}:${column}`);
    }
  }
});

const section = (id, count, style = 'collection') => ({ id, style, items: Array.from({ length: count }, (_, index) => ({ id: `${id}${index}`, record: { title: `${id} ${index}` } })) });
test('two short consecutive sections of the same style share a line only when both fit whole (INI-03)', () => {
  const ids = (sections, width) => shelfRows(sections, width).map(row => row.id);
  assert.deepEqual(ids([section('a', 3), section('b', 2)], 1700), ['a+b']);
  assert.deepEqual(ids([section('a', 3), section('b', 2)], 700), ['a', 'b']);
  assert.deepEqual(ids([section('a', 3), section('b', 12)], 1700), ['a', 'b']);
  assert.deepEqual(ids([section('a', 3), section('b', 4, 'compactSong')], 1700), ['a', 'b']);
  assert.deepEqual(ids([section('a', 3), section('b', 2), section('c', 1)], 1700), ['a+b', 'c']);
});
test('featured collections pair beside the first short shelf on wide screens (INI-03)', () => {
  assert.equal(canPairFeatured(1, section('listen', 3), 720), false);
  assert.equal(canPairFeatured(1, section('listen', 3), 860), false);
  assert.equal(canPairFeatured(1, section('listen', 3), 1200), true);
  assert.equal(canPairFeatured(1, section('listen', 3), 1808), true);
  assert.equal(canPairFeatured(1, section('many', 10), 1808), false);
  assert.equal(canPairFeatured(2, section('listen', 3), 1200), false);
  assert.equal(canPairFeatured(2, section('listen', 3), 1808), true);
  assert.equal(canPairFeatured(3, section('listen', 3), 1808), false);
});
test('shelf height reserves the second title line only when a title needs it (INI-05)', () => {
  const short = shelfHeight(section('a', 3), 1200, () => 50), long = shelfHeight(section('a', 3), 1200, () => 400);
  assert.equal(short, SHELF.heading + SHELF.card + 49 + SHELF.bottom);
  assert.equal(long - short, 19);
});

test('library list splits who made it from the year or number of songs (BIB-06)', () => {
  assert.deepEqual(libraryRow({ kind: 'album', subtitle: 'Album • Ysy A • 2018' }), { credits: 'Ysy A', detail: '2018' });
  assert.deepEqual(libraryRow({ kind: 'playlist', subtitle: 'owner • 96 songs' }), { credits: 'owner', detail: '96 songs' });
  assert.deepEqual(libraryRow({ kind: 'artist', subtitle: '243 songs' }), { credits: '', detail: '243 songs' });
  assert.deepEqual(libraryRow({ kind: 'playlist', subtitle: null }), { credits: '', detail: '' });
});
