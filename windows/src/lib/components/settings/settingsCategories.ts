import { normalized } from '$lib/home/settings';
import type { AuthStatusDto } from '$lib/types';
import type { UpdaterController } from '$lib/updater/controller';

/** Settings sections and categories (extends Apple's core categories with Lyrics & Storage). */
export type SettingsSectionId = 'app' | 'content' | 'account';
export type SettingsCategoryId =
  | 'general'
  | 'playback'
  | 'lyrics'
  | 'appearance'
  | 'shortcuts'
  | 'homeFeed'
  | 'visualProviders'
  | 'account'
  | 'storage';

export interface SettingsCategoryDefinition {
  id: SettingsCategoryId;
  section: SettingsSectionId;
  titleKey: string;
  subtitleKey: string;
}

export interface SettingsSearchItem {
  id: string;
  category: SettingsCategoryId;
  titleKey: string;
  subtitleKey?: string;
  /** Proper name shown instead of `titleKey` (lyrics sources). */
  name?: string;
  keywords?: readonly string[];
}

export const settingsSections: readonly SettingsSectionId[] = ['app', 'content', 'account'];
export const settingsSectionKey = (section: SettingsSectionId) => `windows.settings.section.${section}`;

export const settingsCategories: readonly SettingsCategoryDefinition[] = [
  { id: 'general', section: 'app', titleKey: 'settings.category.general', subtitleKey: 'windows.settings.subtitle.general' },
  { id: 'playback', section: 'app', titleKey: 'settings.category.playback', subtitleKey: 'windows.settings.subtitle.playback' },
  { id: 'lyrics', section: 'app', titleKey: 'windows.settings.category.lyrics', subtitleKey: 'windows.settings.subtitle.lyrics' },
  { id: 'appearance', section: 'app', titleKey: 'settings.category.appearance', subtitleKey: 'windows.settings.subtitle.appearance' },
  { id: 'shortcuts', section: 'app', titleKey: 'settings.category.shortcuts', subtitleKey: 'windows.settings.subtitle.shortcuts' },
  { id: 'storage', section: 'app', titleKey: 'windows.settings.category.storage', subtitleKey: 'windows.settings.subtitle.storage' },
  { id: 'homeFeed', section: 'content', titleKey: 'settings.category.homeFeed', subtitleKey: 'windows.settings.subtitle.homeFeed' },
  { id: 'visualProviders', section: 'content', titleKey: 'settings.category.visualProviders', subtitleKey: 'windows.settings.subtitle.visualProviders' },
  { id: 'account', section: 'account', titleKey: 'settings.category.account', subtitleKey: 'windows.settings.subtitle.account' },
];

/** Names of the sortable lyrics sources, so searching one leads to its own row. */
const LYRICS_SOURCE_NAMES = [
  ['unison', 'Unison'], ['lyricsplus', 'LyricsPlus'], ['lrcred', 'Lrc.Red'], ['boidu', 'Boidu'], ['lrclib', 'LRCLIB'],
  ['youtube', 'YouTube Music'], ['netease', 'Netease'], ['qq', 'QQ Music'], ['kugou', 'Kugou'],
] as const;

/** Row-level searchable index for instant jumping to any individual setting. */
export const settingsSearchIndex: readonly SettingsSearchItem[] = [
  { id: 'language', category: 'general', titleKey: 'settings.language', keywords: ['idioma', 'language', 'english', 'espanol'] },
  { id: 'play-on-start', category: 'general', titleKey: 'windows.settings.playOnStart', subtitleKey: 'windows.settings.playOnStart.hint', keywords: ['startup', 'inicio', 'resume', 'reanudar'] },
  { id: 'search-videos', category: 'general', titleKey: 'settings.search.showVideos', subtitleKey: 'settings.search.showVideos.hint', keywords: ['video', 'youtube', 'buscar', 'search'] },
  { id: 'auto-updates', category: 'general', titleKey: 'windows.settings.autoCheckUpdates', subtitleKey: 'windows.settings.autoCheckUpdates.hint', keywords: ['update', 'actualizacion', 'github', 'version'] },
  { id: 'about-releases', category: 'general', titleKey: 'windows.settings.about.releases', subtitleKey: 'windows.settings.about.releases.hint', keywords: ['github', 'changelog', 'releases', 'acerca'] },

  { id: 'autoplay', category: 'playback', titleKey: 'windows.settings.autoplay', subtitleKey: 'windows.settings.autoplay.hint', keywords: ['radio', 'automix', 'autoplay', 'continuar'] },
  { id: 'sticky-shuffle', category: 'playback', titleKey: 'windows.settings.stickyShuffle', subtitleKey: 'windows.settings.stickyShuffle.hint', keywords: ['shuffle', 'aleatorio', 'sticky'] },
  { id: 'prevent-duplicates', category: 'playback', titleKey: 'windows.settings.preventDuplicates', subtitleKey: 'windows.settings.preventDuplicates.hint', keywords: ['duplicados', 'duplicates', 'cola', 'queue'] },
  { id: 'queue-selection', category: 'playback', titleKey: 'queue.selection.label', subtitleKey: 'queue.selection.hint', keywords: ['cola', 'queue', 'recomendaciones'] },
  { id: 'normalize-volume', category: 'playback', titleKey: 'windows.settings.normalizeVolume', subtitleKey: 'windows.settings.normalizeVolume.hint', keywords: ['loudness', 'replaygain', 'normalizar', 'volumen', 'audio'] },
  { id: 'exponential-volume', category: 'playback', titleKey: 'windows.settings.exponentialVolume', subtitleKey: 'windows.settings.exponentialVolumeHint', keywords: ['volumen', 'exponencial', 'audio', 'curva'] },
  { id: 'sidebar-bottom', category: 'playback', titleKey: 'settings.sidebarBottomContent.label', subtitleKey: 'settings.sidebarBottomContent.hint', keywords: ['panel', 'lateral', 'sidebar', 'letras', 'cola'] },

  { id: 'lyrics-source', category: 'lyrics', titleKey: 'windows.settings.lyrics.defaultSource', subtitleKey: 'windows.settings.lyrics.defaultSource.hint', keywords: ['fuente', 'proveedor', 'provider'] },
  { id: 'lyrics-mode', category: 'lyrics', titleKey: 'windows.settings.lyrics.mode', subtitleKey: 'windows.settings.lyrics.mode.hint', keywords: ['karaoke', 'lectura', 'reading', 'blur'] },
  { id: 'lyrics-size', category: 'lyrics', titleKey: 'windows.settings.lyrics.fontSize', subtitleKey: 'windows.settings.lyrics.fontSize.hint', keywords: ['tamano', 'size', 'fuente', 'font', 'texto'] },
  { id: 'lyrics-motion', category: 'lyrics', titleKey: 'windows.settings.lyrics.wordMotion', subtitleKey: 'windows.settings.lyrics.wordMotion.hint', keywords: ['animacion', 'motion', 'palabra', 'karaoke'] },
  { id: 'lyrics-translations', category: 'lyrics', titleKey: 'windows.settings.lyrics.translations', subtitleKey: 'windows.settings.lyrics.translations.hint', keywords: ['traduccion', 'translation'] },
  { id: 'lyrics-romanization', category: 'lyrics', titleKey: 'windows.settings.lyrics.romanization', subtitleKey: 'windows.settings.lyrics.romanization.hint', keywords: ['romanizacion', 'romanization', 'fonetica'] },
  { id: 'lyrics-sources', category: 'lyrics', titleKey: 'lyrics.sources.title', subtitleKey: 'lyrics.sources.hint', keywords: ['proveedor', 'provider', 'orden', 'order'] },
  { id: 'lyrics-prefer-words', category: 'lyrics', titleKey: 'lyrics.sources.preferWords', subtitleKey: 'lyrics.sources.preferWordsHint', keywords: ['priorizar', 'karaoke', 'word'] },
  ...LYRICS_SOURCE_NAMES.map(([id, name]) => ({ id: `lyrics-source-${id}`, category: 'lyrics' as const, titleKey: 'lyrics.sources.title', name })),

  { id: 'sidebar-layout', category: 'appearance', titleKey: 'settings.sidebarLayout', keywords: ['lista', 'cuadricula', 'grid', 'list', 'sidebar'] },
  { id: 'sidebar-style', category: 'appearance', titleKey: 'windows.settings.sidebarStyle', subtitleKey: 'windows.settings.sidebarStyle.hint', keywords: ['vidrio', 'glass', 'floating', 'solid'] },
  { id: 'sidebar-collapse', category: 'appearance', titleKey: 'windows.settings.sidebarCollapse', subtitleKey: 'windows.settings.sidebarCollapse.hint', keywords: ['contraer', 'collapse', 'icons', 'ocultar'] },
  { id: 'interface-scale', category: 'appearance', titleKey: 'windows.settings.interfaceScale', subtitleKey: 'windows.settings.interfaceScale.hint', keywords: ['zoom', 'escala', 'scale', 'tamano'] },
  { id: 'rail-arrows', category: 'appearance', titleKey: 'windows.settings.railArrows', subtitleKey: 'windows.settings.railArrows.hint', keywords: ['flechas', 'arrows', 'carrusel', 'estantes', 'filas'] },
  { id: 'scroll-indicator', category: 'appearance', titleKey: 'windows.settings.scrollIndicator', subtitleKey: 'windows.settings.scrollIndicator.hint', keywords: ['scroll', 'barra', 'desplazamiento'] },
  { id: 'liquid-glass', category: 'appearance', titleKey: 'windows.settings.liquidGlass', subtitleKey: 'windows.settings.liquidGlass.hint', keywords: ['vidrio', 'glass', 'cristal', 'transparencia', 'acrilico', 'efecto', 'macos'] },
  { id: 'fluid-motion', category: 'appearance', titleKey: 'windows.settings.fluidMotion', subtitleKey: 'windows.settings.fluidMotion.hint', keywords: ['animacion', 'animaciones', 'movimiento', 'motion', 'rebote', 'resorte', 'efecto', 'macos'] },
  { id: 'home-background', category: 'appearance', titleKey: 'settings.homeBackground', subtitleKey: 'settings.homeBackground.hint', keywords: ['fondo', 'ambient', 'inicio'] },
  { id: 'fullscreen-backdrop', category: 'appearance', titleKey: 'windows.settings.fullscreenBackdrop', subtitleKey: 'windows.settings.fullscreenBackdrop.hint', keywords: ['pantalla completa', 'fullscreen', 'fondo', 'backdrop', 'solido'] },
  { id: 'album-card-style', category: 'appearance', titleKey: 'windows.settings.albumCardStyle', subtitleKey: 'windows.settings.albumCardStyle.hint', keywords: ['tarjetas', 'album', 'tinted', 'white'] },
  { id: 'animated-artwork', category: 'appearance', titleKey: 'settings.animatedArtwork', subtitleKey: 'settings.animatedArtwork.hint', keywords: ['caratula', 'animada', 'motion', 'artwork'] },

  { id: 'shortcuts-list', category: 'shortcuts', titleKey: 'settings.category.shortcuts', subtitleKey: 'windows.settings.subtitle.shortcuts', keywords: ['atajos', 'teclado', 'hotkeys', 'ctrl', 'espacio', 'f11'] },
  { id: 'home-sources', category: 'homeFeed', titleKey: 'windows.settings.home.featured', subtitleKey: 'windows.settings.home.featured.hint', keywords: ['inicio', 'feed', 'fuentes', 'recomendaciones', 'albumes', 'playlists'] },
  { id: 'home-shelves', category: 'homeFeed', titleKey: 'windows.settings.home.shelves', subtitleKey: 'windows.settings.home.shelves.hint', keywords: ['inicio', 'feed', 'categorias', 'filas', 'ocultar'] },
  { id: 'home-order', category: 'homeFeed', titleKey: 'windows.settings.home.order', subtitleKey: 'windows.settings.home.order.hint', keywords: ['estantes', 'youtube'] },
  { id: 'visual-providers', category: 'visualProviders', titleKey: 'windows.visualProvider.use', subtitleKey: 'windows.visualProvider.use.hint', keywords: ['canvas', 'spotify', 'visual', 'plugin', 'complemento', 'token', 'proveedor'] },

  { id: 'enable-history', category: 'account', titleKey: 'windows.settings.enableHistory', subtitleKey: 'windows.settings.enableHistory.hint', keywords: ['historial', 'history', 'privacidad', 'privacy', 'incognito'] },
  { id: 'privacy', category: 'account', titleKey: 'windows.settings.group.privacy', subtitleKey: 'windows.settings.privacy.session', keywords: ['dpapi', 'sesion', 'session', 'cookies'] },
  { id: 'external-services', category: 'account', titleKey: 'windows.settings.privacy.servicesTitle', subtitleKey: 'windows.settings.privacy.services', keywords: ['privacidad', 'privacy', 'terceros', 'genius', 'spotify', 'apple music', 'github'] },

  { id: 'storage-audio', category: 'storage', titleKey: 'windows.settings.storage.audioCache', subtitleKey: 'windows.settings.storage.audioCache.hint', keywords: ['cache', 'mpv', 'audio', 'disco', 'espacio'] },
  { id: 'storage-artwork', category: 'storage', titleKey: 'windows.settings.storage.artworkCache', subtitleKey: 'windows.settings.storage.artworkCache.hint', keywords: ['cache', 'caratulas', 'artwork', 'video'] },
  { id: 'storage-visual-provider', category: 'storage', titleKey: 'windows.settings.storage.visualProviderCache', subtitleKey: 'windows.settings.storage.visualProviderCache.hint', keywords: ['cache', 'visual', 'canvas'] },
  { id: 'storage-folder', category: 'storage', titleKey: 'windows.settings.storage.openFolder', subtitleKey: 'windows.settings.storage.openFolder.hint', keywords: ['carpeta', 'folder', 'sqlite', 'database', 'datos'] },
];

const itemTitle = (item: SettingsSearchItem, translate: (key: string) => string) => item.name ?? translate(item.titleKey);

export function matchingSettings(query: string, translate: (key: string) => string): SettingsSearchItem[] {
  const needle = normalized(query);
  if (!needle) return [];
  return settingsSearchIndex.filter(item => {
    if (normalized(itemTitle(item, translate)).includes(needle)) return true;
    if (item.subtitleKey && normalized(translate(item.subtitleKey)).includes(needle)) return true;
    return item.keywords?.some(kw => normalized(kw).includes(needle)) ?? false;
  });
}

/** Sections named like the query or holding a matching setting. Section descriptions are not searched: nobody could tell why they matched (CFG-13). */
export function matchingCategories(query: string, translate: (key: string) => string): SettingsCategoryDefinition[] {
  const needle = normalized(query);
  if (!needle) return [...settingsCategories];
  const matchedByRow = new Set(matchingSettings(needle, translate).map(item => item.category));
  return settingsCategories.filter(category => matchedByRow.has(category.id) || normalized(translate(category.titleKey)).includes(needle));
}

export interface SettingsSearchGroup {
  category: SettingsCategoryDefinition;
  items: { item: SettingsSearchItem; title: string; detail: string | null }[];
}
/** Search results in menu order: each section with its matching settings. `detail` is only there when the match is in the explanation. */
export function searchGroups(query: string, translate: (key: string) => string): SettingsSearchGroup[] {
  const needle = normalized(query);
  const found = matchingSettings(query, translate);
  return matchingCategories(query, translate).map(category => ({
    category,
    items: found.filter(item => item.category === category.id).map(item => {
      const title = itemTitle(item, translate), hint = item.subtitleKey ? translate(item.subtitleKey) : '';
      return { item, title, detail: !normalized(title).includes(needle) && normalized(hint).includes(needle) ? hint : null };
    }),
  }));
}

/** Splits a text around the part that matches the query, ignoring case and accents; long texts start `lead` characters before it. */
export function highlightParts(value: string, query: string, lead = Infinity): [string, string, string] {
  const fold = (char: string) => char.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '').charAt(0) || char;
  const chars = [...value.normalize('NFC')], needle = normalized(query);
  const start = needle ? chars.map(fold).join('').indexOf(needle) : -1;
  if (start < 0) return [value, '', ''];
  const end = start + needle.length;
  let from = 0;
  if (start > lead) { const space = chars.indexOf(' ', start - lead); from = space < 0 || space >= start ? start : space + 1; }
  return [(from ? '…' : '') + chars.slice(from, start).join(''), chars.slice(start, end).join(''), chars.slice(end).join('')];
}

/** App-level services the page makes available to Settings without threading props through Home. */
export const SETTINGS_HOST_CONTEXT = Symbol('settings-host');
export interface SettingsHost {
  readonly auth: AuthStatusDto;
  readonly updater: UpdaterController;
  login(): void;
  cancelLogin(): void;
  logout(): void;
}
