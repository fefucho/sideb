/** Mirrors `--shelf-gap`. */
export const SHELF_GAP = 18;
const TARGET = 180;

/** Whole cards per view of a shelf and the width that makes them end exactly at the page margin (BIB-09). */
export function shelfCards(width: number): { count: number; cardWidth: number } {
  const count = Math.max(1, Math.round((Math.max(0, width) + SHELF_GAP) / (TARGET + SHELF_GAP)));
  return { count, cardWidth: Math.max(0, Math.floor((width - SHELF_GAP * (count - 1)) / count)) };
}
