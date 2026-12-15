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
  { id: 'homeFeed', section: 'content', titleKey: 'settings.category.homeFeed', subtitleKey: 'windows.settings.subtitle.homeFeed' },
  { id: 'visualProviders', section: 'content', titleKey: 'settings.category.visualProviders', subtitleKey: 'windows.settings.subtitle.visualProviders' },
  { id: 'account', section: 'account', titleKey: 'settings.category.account', subtitleKey: 'windows.settings.subtitle.account' },
  { id: 'storage', section: 'account', titleKey: 'windows.settings.category.storage', subtitleKey: 'windows.settings.subtitle.storage' },
];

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

  { id: 'lyrics-source', category: 'lyrics', titleKey: 'windows.settings.lyrics.defaultSource', subtitleKey: 'windows.settings.lyrics.defaultSource.hint', keywords: ['lrclib', 'lyricsplus', 'unison', 'netease', 'qq', 'kugou', 'fuente', 'provider'] },
  { id: 'lyrics-mode', category: 'lyrics', titleKey: 'windows.settings.lyrics.mode', subtitleKey: 'windows.settings.lyrics.mode.hint', keywords: ['karaoke', 'lectura', 'reading', 'blur'] },
  { id: 'lyrics-size', category: 'lyrics', titleKey: 'windows.settings.lyrics.fontSize', subtitleKey: 'windows.settings.lyrics.fontSize.hint', keywords: ['tamano', 'size', 'fuente', 'font', 'texto'] },
  { id: 'lyrics-motion', category: 'lyrics', titleKey: 'windows.settings.lyrics.wordMotion', subtitleKey: 'windows.settings.lyrics.wordMotion.hint', keywords: ['animacion', 'motion', 'palabra', 'karaoke'] },
  { id: 'lyrics-translations', category: 'lyrics', titleKey: 'windows.settings.lyrics.translations', subtitleKey: 'windows.settings.lyrics.translations.hint', keywords: ['traduccion', 'translation'] },
  { id: 'lyrics-romanization', category: 'lyrics', titleKey: 'windows.settings.lyrics.romanization', subtitleKey: 'windows.settings.lyrics.romanization.hint', keywords: ['romanizacion', 'romanization', 'fonetica'] },
  { id: 'lyrics-boidu', category: 'lyrics', titleKey: 'windows.settings.lyrics.boidu', subtitleKey: 'windows.settings.lyrics.boidu.hint', keywords: ['boidu', 'proveedor', 'synced'] },

  { id: 'sidebar-layout', category: 'appearance', titleKey: 'settings.sidebarLayout', keywords: ['lista', 'cuadricula', 'grid', 'list', 'sidebar'] },
  { id: 'sidebar-style', category: 'appearance', titleKey: 'windows.settings.sidebarStyle', subtitleKey: 'windows.settings.sidebarStyle.hint', keywords: ['vidrio', 'glass', 'floating', 'solid'] },
  { id: 'sidebar-collapse', category: 'appearance', titleKey: 'windows.settings.sidebarCollapse', subtitleKey: 'windows.settings.sidebarCollapse.hint', keywords: ['contraer', 'collapse', 'icons', 'ocultar'] },
  { id: 'interface-scale', category: 'appearance', titleKey: 'windows.settings.interfaceScale', subtitleKey: 'windows.settings.interfaceScale.hint', keywords: ['zoom', 'escala', 'scale', 'tamano'] },
  { id: 'scroll-indicator', category: 'appearance', titleKey: 'windows.settings.scrollIndicator', subtitleKey: 'windows.settings.scrollIndicator.hint', keywords: ['scroll', 'barra', 'desplazamiento'] },
  { id: 'home-background', category: 'appearance', titleKey: 'settings.homeBackground', subtitleKey: 'settings.homeBackground.hint', keywords: ['fondo', 'ambient', 'inicio'] },
  { id: 'fullscreen-backdrop', category: 'appearance', titleKey: 'windows.settings.fullscreenBackdrop', subtitleKey: 'windows.settings.fullscreenBackdrop.hint', keywords: ['pantalla completa', 'fullscreen', 'fondo', 'backdrop', 'solido'] },
  { id: 'album-card-style', category: 'appearance', titleKey: 'windows.settings.albumCardStyle', subtitleKey: 'windows.settings.albumCardStyle.hint', keywords: ['tarjetas', 'album', 'tinted', 'white'] },
  { id: 'animated-artwork', category: 'appearance', titleKey: 'settings.animatedArtwork', subtitleKey: 'settings.animatedArtwork.hint', keywords: ['caratula', 'animada', 'motion', 'artwork'] },

  { id: 'shortcuts-list', category: 'shortcuts', titleKey: 'settings.category.shortcuts', subtitleKey: 'windows.settings.subtitle.shortcuts', keywords: ['atajos', 'teclado', 'hotkeys', 'ctrl', 'espacio', 'f11'] },
  { id: 'home-sources', category: 'homeFeed', titleKey: 'windows.settings.group.sources', subtitleKey: 'settings.sourcesHint', keywords: ['inicio', 'feed', 'estantes', 'categorias', 'fuentes'] },
  { id: 'visual-providers', category: 'visualProviders', titleKey: 'settings.category.visualProviders', subtitleKey: 'windows.settings.subtitle.visualProviders', keywords: ['canvas', 'spotify', 'visual', 'plugin', 'token'] },

  { id: 'enable-history', category: 'account', titleKey: 'windows.settings.enableHistory', subtitleKey: 'windows.settings.enableHistory.hint', keywords: ['historial', 'history', 'privacidad', 'privacy', 'incognito'] },
  { id: 'session-storage', category: 'account', titleKey: 'windows.settings.sessionStorage', keywords: ['dpapi', 'sesion', 'session', 'cookies', 'privacidad'] },

  { id: 'storage-audio', category: 'storage', titleKey: 'windows.settings.storage.audioCache', subtitleKey: 'windows.settings.storage.audioCache.hint', keywords: ['cache', 'mpv', 'audio', 'disco', 'espacio'] },
  { id: 'storage-artwork', category: 'storage', titleKey: 'windows.settings.storage.artworkCache', subtitleKey: 'windows.settings.storage.artworkCache.hint', keywords: ['cache', 'caratulas', 'artwork', 'video'] },
  { id: 'storage-visual-provider', category: 'storage', titleKey: 'windows.settings.storage.visualProviderCache', subtitleKey: 'windows.settings.storage.visualProviderCache.hint', keywords: ['cache', 'visual', 'canvas'] },
  { id: 'storage-folder', category: 'storage', titleKey: 'windows.settings.storage.openFolder', subtitleKey: 'windows.settings.storage.openFolder.hint', keywords: ['carpeta', 'folder', 'sqlite', 'database', 'datos'] },
];

export function matchingSettings(query: string, translate: (key: string) => string): SettingsSearchItem[] {
  const needle = normalized(query);
  if (!needle) return [];
  return settingsSearchIndex.filter(item => {
    if (normalized(translate(item.titleKey)).includes(needle)) return true;
    if (item.subtitleKey && normalized(translate(item.subtitleKey)).includes(needle)) return true;
    return item.keywords?.some(kw => normalized(kw).includes(needle)) ?? false;
  });
}

/** Sidebar search: case/diacritic-insensitive match over category title, subtitle, or any setting inside it. */
export function matchingCategories(query: string, translate: (key: string) => string): SettingsCategoryDefinition[] {
  const needle = normalized(query);
  if (!needle) return [...settingsCategories];
  const matchedByRow = new Set(matchingSettings(needle, translate).map(item => item.category));
  return settingsCategories.filter(category =>
    matchedByRow.has(category.id)
    || normalized(translate(category.titleKey)).includes(needle)
    || normalized(translate(category.subtitleKey)).includes(needle)
  );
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
