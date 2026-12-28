import { titleWidth } from '../horizontal/titleWidth';
import type { HomeSectionPresentation } from './presentation';

/** Vertical rhythm of the Inicio shelves: the declared height is the drawn one, with the same air after every section (INI-05). */
export const SHELF = { heading: 44, gap: 16, bottom: 32, card: 160, cardNarrow: 140, song: 330, songNarrow: 286, songRow: 56, songRows: 4, pairGap: 32 } as const;
const NARROW = 760;

type Section = Pick<HomeSectionPresentation, 'style' | 'items'>;
export const shelfItemWidth = (section: Section, width: number) => section.style === 'compactSong'
  ? width < NARROW ? SHELF.songNarrow : SHELF.song : width < NARROW ? SHELF.cardNarrow : SHELF.card;
const shelfColumns = (section: Section) => Math.ceil(section.items.length / (section.style === 'compactSong' ? SHELF.songRows : 1));

/** Cards only: cover, one or two title lines and one line of credits; the second line is reserved when some title needs it. */
export function shelfBody(section: Section, width: number, measure = titleWidth): number {
  if (section.style === 'compactSong') return Math.min(SHELF.songRows, section.items.length) * (SHELF.songRow + 1) - 1;
  const card = shelfItemWidth(section, width);
  return card + 49 + (section.items.some(item => measure(item.record.title) > card - 1) ? 19 : 0);
}
export const shelfHeight = (section: Section, width: number, measure = titleWidth) => SHELF.heading + shelfBody(section, width, measure) + SHELF.bottom;

export interface ShelfRow { id: string; sections: HomeSectionPresentation[] }
/** Featured collections (1–2 wide banners) share the row with the first short shelf on wide screens (INI-03). */
export function canPairFeatured(collectionCount: number, first: HomeSectionPresentation | undefined, width: number, gutter = 32): boolean {
  if (!first || collectionCount < 1 || collectionCount > 2) return false;
  const useful = width - 2 * gutter;
  const shelfWidth = shelfColumns(first) * (shelfItemWidth(first, width) + SHELF.gap) - SHELF.gap;
  const lead = collectionCount === 1 ? Math.min(560, (useful - SHELF.pairGap) / 2) : (useful - SHELF.pairGap) / 2;
  const minLead = collectionCount === 1 ? 420 : 760;
  return lead >= minLead && shelfWidth <= useful - SHELF.pairGap - lead;
}
/** Two consecutive short sections share a line when each one fits whole in its half (INI-03). Order never changes. */
export function shelfRows(sections: HomeSectionPresentation[], width: number, gutter = 32): ShelfRow[] {
  const half = (width - 2 * gutter - SHELF.pairGap) / 2;
  const fits = (section: HomeSectionPresentation) => shelfColumns(section) * (shelfItemWidth(section, width) + SHELF.gap) - SHELF.gap <= half;
  const rows: ShelfRow[] = [];
  for (let index = 0; index < sections.length; index++) {
    const first = sections[index], second = sections[index + 1];
    const pair = second && first.style === second.style && fits(first) && fits(second);
    rows.push({ id: pair ? `${first.id}+${second.id}` : first.id, sections: pair ? [first, second] : [first] });
    if (pair) index++;
  }
  return rows;
}
