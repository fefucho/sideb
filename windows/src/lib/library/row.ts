import type { BrowseCardDto } from '../types';

const YEAR = /^(?:19|20)\d{2}$/;
const AMOUNT = /^[\d.,]+\+?\s+(?:songs?|tracks?|canci[oó]n(?:es)?|pistas?)$/i;
const KIND = /^(?:album|álbum|single|sencillo|ep|playlist)$/i;

/** Splits the provider subtitle for the list view: who made it, and the year or the number of songs (BIB-06). */
export function libraryRow(card: BrowseCardDto): { credits: string; detail: string } {
  const parts = (card.subtitle ?? '').split(/[•·]/).map(part => part.trim()).filter(Boolean);
  const detail = parts.find(part => (card.kind === 'album' ? YEAR : AMOUNT).test(part)) ?? '';
  return { credits: parts.filter(part => part !== detail && !KIND.test(part)).join(' • '), detail };
}
