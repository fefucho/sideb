/**
 * Pure geometry/policy shared by the side player pieces. Ported from macOS
 * `PlaybackSidebarLayout`, `SidebarArtworkLayout` and `SidebarArtworkScrollState`;
 * all values are CSS pixels. Components only apply what these functions return.
 */
export type SidebarPanel = 'lyrics' | 'artwork' | 'queue';

export const sidebarLayout = {
  headerHeight: 58,
  metadataHeight: 68,
  /** Every tab starts its content 16 px under the section selector, which ends 9 px above the header edge (LAT-11). */
  contentTop: 65,
  /** One side margin for every tab: cover, title, lists, lyrics, progress and volume (`--panel-inset`). */
  contentInset: 20,
  /** Cover → title text; the title glyphs sit ~6 px below the metadata frame top. */
  metadataSpacing: 17,
  /** Artist glyph → progress bar. The metadata frame leaves ~20 px under the artist line. */
  progressGap: 28,
  /** Blank strip above the progress bar, inside the fixed controls. */
  controlsTop: 12,
  /** Lyrics/queue footers put the metadata over the controls: frame + progressGap - 20 - controlsTop. */
  leadHeight: 64,
  /** Header of the recommendations sheet, always visible over the controls in «Ahora suena» (LAT-09). */
  sheetHeaderHeight: 40,
  /** One recommended song (`SIDEBAR_ROW_HEIGHT.track`). */
  recommendedRowHeight: 54,
  /** «A continuación»: heading and margins, then one row per song. */
  upcomingChrome: 42,
  upcomingRowHeight: 48,
  upcomingRowMax: 56,
  upcomingLimit: 8,
  /** The cover gives up to this much so at least the next song fits. */
  coverGive: 28,
  /** Shorter panels: the next song in a single line, for which the cover shrinks down to `coverMin`. */
  upcomingLineHeight: 42,
  coverMin: 176,
  /** Under this panel height the controls use the compact Play button. */
  compactPanelHeight: 760,
  lyricsPreviewFontSize: 26,
} as const;

/**
 * Progress, transport and volume: same height and place in the three tabs, pinned to the bottom (LAT-04).
 * 12 top + 27 progress and times + 7 + Play + 8/6 + 32 volume + 12/8 bottom.
 */
export function sidebarControls(panelHeight: number): { compact: boolean; play: number; height: number } {
  const compact = panelHeight < sidebarLayout.compactPanelHeight;
  return compact ? { compact, play: 64, height: 156 } : { compact, play: 78, height: 176 };
}
/** Height of the fixed footer: the controls, plus the track metadata in Letras and Cola. */
export function sidebarFooterHeight(panelHeight: number, panel: SidebarPanel = 'lyrics'): number {
  return sidebarControls(panelHeight).height + (panel === 'artwork' ? 0 : sidebarLayout.leadHeight);
}

export interface NowPlayingLayoutInput {
  /** Panel width and height of the area between the top of the panel and the fixed controls. */
  width: number; height: number;
  portrait: boolean;
  content: 'queue' | 'lyrics';
  /** Songs waiting in the queue. */
  upcoming: number;
  /** False once the feed answered with nothing to show: its room goes to the queue. */
  recommendations: boolean;
}
export interface NowPlayingLayout {
  /** Room kept under the metadata for «A continuación» and the recommendations sheet. */
  reserve: number;
  blockTop: number; blockHeight: number;
  upcomingRows: number; upcomingRowHeight: number;
  /** One line with the next song instead of the list: there is no room for a row (LAT-07). */
  upcomingLine: boolean;
  /** Resting top edge of the recommendations sheet and how many of its songs are visible there. */
  sheetTop: number; recommendedRows: number;
}
/**
 * «Ahora suena» fills the panel: cover, metadata, the next songs that fit (1 to 8) and, over the controls, the
 * recommendations sheet, whose header is always visible and which shows songs when there is room (LAT-07, LAT-09).
 */
export function nowPlayingLayout({ width, height, portrait, content, upcoming, recommendations }: NowPlayingLayoutInput): NowPlayingLayout {
  const { contentTop, contentInset, metadataSpacing, metadataHeight, sheetHeaderHeight: header, recommendedRowHeight: recommended,
    upcomingChrome: chrome, upcomingRowHeight: row, upcomingRowMax, upcomingLimit, coverGive, upcomingLineHeight: line, coverMin } = sidebarLayout;
  if (portrait) return { reserve: header, blockTop: 0, blockHeight: 0, upcomingRows: 0, upcomingRowHeight: row, upcomingLine: false, sheetTop: Math.max(0, height - header), recommendedRows: 0 };
  const cover = Math.max(0, width - contentInset * 2);
  const room = height - contentTop - metadataSpacing - metadataHeight - header;
  let free = Math.max(0, room - cover);
  let next = 0, songs = 0, block = 0, pitch: number = row, single = false;
  if (content === 'lyrics') {
    const card = 110, margins = 20;
    songs = recommendations ? Math.max(0, Math.floor((free - card - margins) / recommended)) : 0;
    block = free - songs * recommended;
    if (block < card) block = 0;
  } else {
    const limit = Math.min(upcomingLimit, Math.max(0, upcoming)), one = chrome + row;
    if (limit && free < one && free >= one - coverGive) free = one;
    if (limit && free >= one) next = 1;
    single = limit > 0 && !next && room - line >= Math.min(cover, coverMin);
    if (single) free = Math.max(free, line);
    const used = () => (next ? chrome + next * row : single ? line : 0) + songs * recommended;
    for (;;) {
      const queueFits = next > 0 && next < limit && used() + row <= free, songFits = recommendations && used() + recommended <= free;
      if (songFits && (songs < next || !queueFits)) songs++;
      else if (queueFits) next++;
      else break;
    }
    pitch = next ? Math.min(upcomingRowMax, row + Math.floor((free - used()) / next)) : row;
    block = next ? chrome + next * pitch : single ? line : 0;
  }
  const sheetTop = Math.max(0, height - header - songs * recommended);
  return { reserve: free + header, blockTop: sheetTop - block, blockHeight: block, upcomingRows: single ? 1 : next, upcomingRowHeight: pitch, upcomingLine: single, sheetTop, recommendedRows: songs };
}

export interface SidebarArtworkGeometry {
  width: number; height: number; portrait: boolean;
  metadataWidth: number; cardSide: number; cardTop: number; metadataTop: number;
  videoWidth: number; videoHeight: number; videoTop: number;
}
/** Square artwork stays a card (title and controls keep the full width under it, LAT-05); only a ready portrait video becomes immersive (full width and height). */
export function sidebarArtworkGeometry(widthPx: number, heightPx: number, portrait: boolean, reserve = 0): SidebarArtworkGeometry {
  const width = Math.max(0, Number.isFinite(widthPx) ? widthPx : 0);
  const height = Math.max(0, Number.isFinite(heightPx) ? heightPx : 0);
  const { headerHeight: header, metadataHeight, metadataSpacing, contentTop, contentInset } = sidebarLayout;
  const cardTop = contentTop;
  const cardSide = Math.max(0, Math.min(width - contentInset * 2, height - reserve - cardTop - metadataSpacing - metadataHeight));
  const metadataTop = portrait ? Math.max(header, height - reserve - 16 - metadataHeight) : cardTop + cardSide + metadataSpacing;
  return {
    width, height, portrait,
    metadataWidth: Math.max(0, width - contentInset * 2),
    cardSide, cardTop, metadataTop,
    videoWidth: portrait ? width : cardSide,
    videoHeight: portrait ? height : cardSide,
    videoTop: portrait ? 0 : cardTop,
  };
}

export interface VideoSize { width: number; height: number }
/**
 * The cover is a square card until a *ready* video frame says otherwise. Reduced motion
 * never leaves the static square poster, even if a portrait frame had been reported.
 */
export function sidebarArtworkPresentation(ready: VideoSize | null, reducedMotion: boolean): { tall: boolean; showVideo: boolean } {
  const showVideo = ready !== null && !reducedMotion;
  return { showVideo, tall: showVideo && ready.height > ready.width };
}

export interface HeroScroll {
  offset: number; progress: number; quantized: number;
  /** The hero (cover) still intersects the viewport. */
  heroVisible: boolean;
  /** Within 5 % of the initial position: video may run. A brief nudge past it suspends, never unmounts. */
  motionActive: boolean;
}
/** `SidebarArtworkScrollState.evaluateScroll` without the recommendation-loading side effects. */
export function heroScroll(offsetY: number, upperHeight: number): HeroScroll {
  const offset = Number.isFinite(offsetY) ? Math.max(0, offsetY) : 0;
  const upper = Math.max(1, Number.isFinite(upperHeight) ? upperHeight : 1);
  const progress = Math.min(Math.max(offset / upper, 0), 1);
  return {
    offset, progress,
    quantized: Math.min(1, Math.max(0, Math.round(progress * 50) / 50)),
    heroVisible: offset < upper,
    motionActive: progress <= 0.05,
  };
}
/**
 * Mac `suspended: !isMotionVisible || panel != .artwork`. Suspension pauses the video and starts the
 * (30 s) idle release inside the artwork controller; the element and its player identity stay mounted.
 */
export function sidebarMotionSuspended(input: { panelActive: boolean; scroll: HeroScroll; reducedMotion: boolean }): boolean {
  return !input.panelActive || input.reducedMotion || !input.scroll.heroVisible || !input.scroll.motionActive;
}
