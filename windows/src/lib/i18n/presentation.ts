import { categoryKey } from '../home/settings';
import { formatPlayCount } from '../detail/playCount';
import { count, text, type AppLanguage } from './index';
import terms from './provider-terms.json';

/*
 * The provider always answers in English (core asks for it on purpose: filters and shelves are recognised by those
 * names). These helpers only change what is drawn, and only in Spanish: identity, ordering and saved settings keep the
 * original text. Whatever is not recognised stays exactly as it came, so song, album and playlist names never change.
 */
const normalize = (raw: string) => raw.trim().toLowerCase().replaceAll('’', "'").replace(/\s+/g, ' ');
type Terms = Record<string, string>;
const headings: Terms = terms.headings, actions: Terms = terms.actions, moods: Terms = terms.moods, kinds: Terms = terms.kinds,
  days: Terms = terms.days, months: Terms = terms.months, monthAbbreviations: Terms = terms.monthAbbreviations;
const own = (source: Terms, key: string): string | undefined => Object.hasOwn(source, key) ? source[key] : undefined;
const capitalized = (value: string) => value.charAt(0).toUpperCase() + value.slice(1);

/** Shelf and section titles. Known families use the shared catalogue; the rest, the Windows dictionary. */
export function providerHeading(raw: string, language: AppLanguage): string {
  const family = categoryKey(raw);
  const known = ['quick-picks', 'speed-dial', 'recommended-albums', 'mixes-for-you', 'listen-again', 'new-releases', 'forgotten-favorites', 'from-library', 'from-community'];
  const other: Record<string, string> = { 'similar artists': 'similar-artists', 'artistas similares': 'similar-artists', 'songs for today': 'songs-for-today', 'canciones para hoy': 'songs-for-today', 'featured playlists': 'featured-playlists', 'listas destacadas': 'featured-playlists', 'more to listen': 'more-to-listen', 'más para escuchar': 'more-to-listen', 'more artists': 'more-artists', 'más artistas': 'more-artists' };
  const key = known.includes(family) ? family : other[raw.toLowerCase()];
  if (key) return text(`provider.heading.${key}`, [], language);
  if (language !== 'es') return raw;
  const name = normalize(raw);
  const match = own(headings, name) ?? own(moods, name);
  if (match) return match;
  const from = /^(playlists|similar to|more from|because you listened to|more like) (by )?(.+)$/i.exec(raw.trim());
  if (from && (from[1].toLowerCase() !== 'playlists' || from[2])) {
    const lead: Terms = { 'playlists': 'Playlists de', 'similar to': 'Parecido a', 'more from': 'Más de', 'because you listened to': 'Porque escuchaste', 'more like': 'Más como' };
    return `${lead[from[1].toLowerCase()]} ${from[3]}`;
  }
  return raw;
}

/** Filter chips, moods and genres, and the short actions of the main search result. */
export function providerLabel(raw: string, language: AppLanguage): string {
  if (language !== 'es') return raw;
  const name = normalize(raw);
  return own(actions, name) ?? own(moods, name) ?? own(headings, name) ?? own(kinds, name) ?? raw;
}

const number = (raw: string, language: AppLanguage) => new Intl.NumberFormat(language, { useGrouping: 'always' }).format(Number(raw.replace(/\D/g, '')));
const amount = (raw: string, language: AppLanguage) => formatPlayCount(raw, language, (key, args, lang) => text(key, args, lang)) ?? raw;
/** "7 hours, 1 minute" → "7 h 1 min"; seconds only show up in collections shorter than an hour. */
function duration(raw: string): string | null {
  if (!/^\d+\+? (?:hours?|minutes?|seconds?)(?:, \d+ (?:minutes?|seconds?))*$/i.test(raw)) return null;
  const parts = [...raw.matchAll(/(\d+)(\+?) (hour|minute|second)/gi)].map(([, value, plus, unit]) => `${value}${plus} ${{ hour: 'h', minute: 'min', second: 's' }[unit.toLowerCase()]}`);
  return parts.join(' ');
}
const units: [RegExp, (value: string, language: AppLanguage) => string][] = [
  [/^([\d.,]+)\+? (?:songs?|tracks?)$/i, (value, language) => /[1-9]\d{3}|,/.test(value) ? `${number(value, language)} canciones` : count('common.songCount', Number(value), language)],
  [/^([\d.,]+[KMB]?) views?$/i, (value, language) => `${amount(value, language)} ${value === '1' ? 'vista' : 'vistas'}`],
  [/^([\d.,]+[KMB]?) plays?$/i, (value, language) => `${amount(value, language)} ${value === '1' ? 'reproducción' : 'reproducciones'}`],
  [/^([\d.,]+[KMB]?) subscribers?$/i, (value, language) => `${amount(value, language)}${/[MB]$/i.test(value) ? ' de' : ''} ${value === '1' ? 'suscriptor' : 'suscriptores'}`],
  [/^([\d.,]+[KMB]?) monthly (?:audience|listeners?)$/i, (value, language) => `${amount(value, language)}${/[MB]$/i.test(value) ? ' de' : ''} oyentes mensuales`],
  [/^([\d.,]+) (?:albums?)$/i, (value, language) => `${number(value, language)} ${value === '1' ? 'álbum' : 'álbumes'}`],
  [/^([\d.,]+) episodes?$/i, (value, language) => `${number(value, language)} ${value === '1' ? 'episodio' : 'episodios'}`],
];
function term(raw: string, language: AppLanguage): string {
  const value = raw.trim();
  if (!value) return raw;
  const kind = own(kinds, normalize(value));
  if (kind) return kind;
  for (const [pattern, present] of units) { const match = pattern.exec(value); if (match) return present(match[1], language); }
  const length = duration(value);
  if (length) return length;
  const madeFor = /^made for(?: (.+))?$/i.exec(value);
  if (madeFor) return madeFor[1] ? `Hecha para ${madeFor[1]}` : 'Hecha para';
  const updated = /^updated (.+)$/i.exec(value);
  if (updated) return `Actualizada ${updatedDate(updated[1])}`;
  const more = /^(.+), and more$/i.exec(value);
  return more ? `${more[1]} y más` : raw;
}
function updatedDate(raw: string): string {
  const value = normalize(raw);
  if (value === 'today') return 'hoy';
  if (value === 'yesterday') return 'ayer';
  const ago = /^(\d+) (day|week|month|year)s? ago$/.exec(value);
  if (ago) return `hace ${ago[1]} ${{ day: ['día', 'días'], week: ['semana', 'semanas'], month: ['mes', 'meses'], year: ['año', 'años'] }[ago[2]]![ago[1] === '1' ? 0 : 1]}`;
  return raw;
}
/**
 * Metadata lines of the provider ("138 views • 96 tracks • 7 hours, 1 minute", "Made for …", "Album"). Each fragment
 * is read on its own; the spaces around it are kept so split runs still join correctly.
 */
export function providerText(raw: string | null | undefined, language: AppLanguage): string {
  if (!raw) return '';
  if (language !== 'es') return raw;
  return raw.split(/(\s*[•·]\s*)/).map((part, index) => {
    if (index % 2) return part;
    const shown = term(part, language);
    return shown === part ? part : `${/^\s*/.exec(part)![0]}${shown.trim()}${/\s*$/.exec(part)![0]}`;
  }).join('');
}

/** Provider dates in the app language: "Last week", "Monday", "September 1, 2009", "Jan 3, 2024", "June 2024". */
export function providerDate(raw: string, language: AppLanguage): string {
  const value = raw.trim(), name = normalize(value);
  if (language !== 'es') {
    const spanish: Terms = { hoy: 'Today', ayer: 'Yesterday' };
    return own(spanish, name) ?? value;
  }
  const relative = own(headings, name);
  if (relative) return relative;
  const day = own(days, name);
  if (day) return capitalized(day);
  const full = /^([a-z]+)\.? (\d{1,2}),? (\d{4})$/i.exec(value);
  if (full) {
    const month = own(months, full[1].toLowerCase()) ?? own(monthAbbreviations, full[1].toLowerCase().slice(0, 3));
    return month ? `${Number(full[2])} de ${own(months, full[1].toLowerCase()) ? month : `${month}.`} de ${full[3]}` : value;
  }
  const partial = /^([a-z]+)(?: (\d{4}))?$/i.exec(value), month = partial && own(months, partial[1].toLowerCase());
  return month ? `${capitalized(month)}${partial[2] ? ` de ${partial[2]}` : ''}` : value;
}

/** Own summaries are produced by metadataFor; they are never written back over provider metadata. */
export function collectionSummary(raw: string, language: AppLanguage): string {
  return raw.split(' • ').map(part => {
    if (part === 'Álbum') return text('metadata.album', [], language);
    if (part === 'Sencillo') return text('metadata.single', [], language);
    if (part === 'Playlist') return text('metadata.playlist.short', [], language);
    const quantity = /^(\d+) canci(?:ón|ones)$/.exec(part);
    return quantity ? count('common.songCount', Number(quantity[1]), language) : providerText(part, language);
  }).join(' • ');
}
