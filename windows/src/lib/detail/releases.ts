import type { BrowseCardDto } from '../types';

export type ReleaseOrder = 'newest' | 'oldest' | 'name';
export interface Release { card: BrowseCardDto; year: string | null }
/** One cell of the grid; `label` starts a year, `again` repeats it at the start of a row the year continues on. */
export interface ReleaseCell extends Release { label: boolean; again: boolean }

const yearPart = /^(?:19|20)\d{2}$/;
const parts = (card: BrowseCardDto) => (card.subtitle ?? '').split(/\s*[•·]\s*/).map(part => part.trim()).filter(Boolean);

/** The provider writes "Album • 2008"; the year is presentation data and never comes from the title. */
export const releaseYear = (card: BrowseCardDto): string | null => parts(card).findLast(part => yearPart.test(part)) ?? null;
/** What is left of the line without the year ("Single", "EP"). */
export const releaseKind = (card: BrowseCardDto): string => parts(card).filter(part => !yearPart.test(part)).join(' • ');

/** Ties keep the provider's order; releases without a year always go last. */
export function orderReleases(cards: BrowseCardDto[], order: ReleaseOrder): Release[] {
  const list = cards.map((card, index) => ({ card, year: releaseYear(card), index }));
  if (order === 'name') list.sort((a, b) => a.card.title.localeCompare(b.card.title, undefined, { sensitivity: 'base', numeric: true, ignorePunctuation: true }) || a.index - b.index);
  else list.sort((a, b) => (a.year === null ? 1 : 0) - (b.year === null ? 1 : 0)
    || (order === 'newest' ? Number(b.year) - Number(a.year) : Number(a.year) - Number(b.year)) || a.index - b.index);
  return list.map(({ card, year }) => ({ card, year }));
}

export const RELEASE_GAP = 18;
/** Covers stay close to the shelf size (176 px) at every width. */
export function releaseColumns(width: number, target = 176): { columns: number; cell: number } {
  const columns = Math.max(2, Math.round((width + RELEASE_GAP) / (target + RELEASE_GAP)));
  return { columns, cell: Math.max(0, (width - RELEASE_GAP * (columns - 1)) / columns) };
}

/** Years share rows, so an artist with one album per year does not leave a row of holes for each of them. */
export function releaseRows(releases: Release[], columns: number, byYear: boolean): ReleaseCell[][] {
  const rows: ReleaseCell[][] = [];
  releases.forEach((release, index) => {
    const label = byYear && (index === 0 || releases[index - 1].year !== release.year);
    if (index % columns === 0) rows.push([]);
    rows.at(-1)!.push({ ...release, label, again: byYear && !label && index % columns === 0 });
  });
  return rows;
}
