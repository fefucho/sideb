import { count, text, type AppLanguage } from '../i18n/index';
import { providerText } from '../i18n/presentation';

export interface CollectionFacts { credit: string | null; summary: string }
interface CollectionSize {
  /** Songs already loaded and whether more pages are left. */
  loaded: number; partial?: boolean;
  /** Songs that pass the header's search; null when nothing is being searched. */
  matches?: number | null;
}
const songs = /^([\d.,]+)\+? (?:songs?|tracks?|canci(?:ón|ones))$/i;
const length = /^\d+\+? (?:hours?|minutes?|seconds?|h|min|s)\b/i;
const views = /^(?:[\d.,]+[KMB]?|no) (?:views?|plays?|vistas?)$/i;
const year = /^(?:19|20)\d{2}$/;
/** Already said by the label above the title, or by the privacy of the playlist. */
const kinds = /^(?:album|single|ep|playlist|auto playlist|álbum|sencillo)$/i;

/**
 * One line of facts for a collection header: "96 canciones · 7 h 1 min · 138 vistas", "2008 · 12 canciones · 52 min".
 * The song count is said once: the provider's total when it is known, "98 de 100 canciones disponibles" when some are
 * missing, and "5 de 96 canciones" while searching. What is not a fact (an owner, "Made for …") is the credit.
 */
export function collectionFacts(raw: (string | null | undefined)[], size: CollectionSize, language: AppLanguage): CollectionFacts {
  const parts = raw.flatMap(value => (value ?? '').split(/\s*[•·]\s*/)).map(value => value.trim()).filter(Boolean);
  const number = (value: number) => new Intl.NumberFormat(language, { useGrouping: 'always' }).format(value);
  const total = parts.map(part => songs.exec(part)?.[1]).find(Boolean)?.replace(/\D/g, '');
  const known = total ? Math.max(Number(total), size.loaded) : size.partial ? null : size.loaded;
  let amount: string;
  if (size.matches != null) amount = known === null
    ? text('windows.detail.matchesPartial', [number(size.matches), number(size.loaded)], language)
    : text('windows.detail.matches', [number(size.matches), number(known)], language);
  else if (known === null) amount = text('windows.collection.partialCount', [number(size.loaded)], language);
  else if (!size.partial && known > size.loaded && size.loaded > 0) amount = text('windows.detail.available', [number(size.loaded), number(known)], language);
  else amount = known >= 1000 ? text('windows.detail.songs', [number(known)], language) : count('common.songCount', known, language);
  const shown = (test: RegExp) => parts.filter(part => test.test(part)).map(part => providerText(part, language));
  const credit = parts.filter(part => ![songs, length, views, year, kinds].some(test => test.test(part))).map(part => providerText(part, language));
  return { credit: credit.join(' · ') || null, summary: [...shown(year), amount, ...shown(length), ...shown(views)].join(' · ') };
}
