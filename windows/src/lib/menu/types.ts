import type { AlbumDetailDto, ArtistDetailDto, BrowseCardDto, HomeItemDto, PlaylistDetailDto, QueueEntryDto, SongDto } from '../types';
import { normalizeHomeSongCard } from '../home/songMetadata';
import { contentRating } from '../contentRating';

export type MenuTarget =
  | { kind: 'song'; song: SongDto; entryId?: string; queueRecommendationId?: string; queueRecommendationGeneration?: number; queueRecommendationSession?: number }
  | { kind: 'album'; card: BrowseCardDto; detail?: AlbumDetailDto }
  | { kind: 'artist'; card: BrowseCardDto; detail?: ArtistDetailDto }
  | { kind: 'playlist'; card: BrowseCardDto; detail?: PlaylistDetailDto };
/** Reorder steps of an owned-playlist row; an undefined step is the end of the list. */
export interface MenuMove { up?: () => void; down?: () => void }
/** Player buttons that a narrow bar has no room for (BAR-01); labels come already translated. */
export interface MenuPlayerControl { id: 'shuffle' | 'repeat' | 'lyrics' | 'genius'; label: string; checked?: boolean; run: () => void }
export interface MenuOrigin {
  player?: MenuPlayerControl[];
  move?: MenuMove;
  playbackScope?: 'source';
  view?: string;
  currentId?: string | null;
  playlistId?: string | null;
  playlistOwned?: boolean;
  currentQueueEntryId?: string | null;
  nowPlaying?: boolean;
  /** Bottom player bar only: its "..." menu carries the dislike action (no dedicated button). */
  dislike?: boolean;
}
export interface MenuService { open(event: MouseEvent | KeyboardEvent, target: MenuTarget, origin?: MenuOrigin): void }
export type MenuAction = { type: 'play' | 'shuffle' | 'radio' | 'enqueue-next' | 'enqueue-end' | 'like' | 'save-song' | 'save-collection' | 'subscribe' | 'open' | 'open-album' | 'open-artist' | 'share' | 'remove-playlist' | 'move-up' | 'move-down' | 'remove-queue' | 'dislike' | 'edit-playlist' | 'delete-playlist' | 'new-playlist' }
  | { type: 'add-to-playlist'; playlistId: string }
  | { type: 'player'; control: MenuPlayerControl['id'] }
  | { type: 'sort-playlist'; sort: string };
export type MenuIconName = 'settings' | 'sign-out' | 'play' | 'shuffle' | 'radio' | 'queue-next' | 'queue-end' | 'heart' | 'heart-remove' | 'heart-fill' | 'bookmark' | 'bookmark-fill' | 'music-list' | 'list-add' | 'plus' | 'disc' | 'person' | 'share' | 'trash' | 'move-up' | 'move-down' | 'minus' | 'edit' | 'sort' | 'reorder' | 'history' | 'clock' | 'text' | 'bell' | 'bell-off' | 'refresh' | 'dislike';
export interface MenuItem { id: string; label: string; icon?: MenuIconName; disabled?: boolean; checked?: boolean; action?: MenuAction; children?: MenuItem[]; separator?: boolean;
  /** Cannot be undone: drawn in light red, after a separator. */
  danger?: boolean }
export interface MenuFacts { loggedIn: boolean; likedIds: Set<string>; playlists: BrowseCardDto[] }
export interface MenuRequest { identity?:number; x: number; y: number;
  /** Control that opened the menu; the menu hangs from it instead of covering it. Null for a right click. */
  anchor?: HTMLElement | null;
  /** What the menu acts on (the control or the row under the right click); it stays marked while the menu is open. */
  source?: HTMLElement | null;
  target: MenuTarget; origin: MenuOrigin; focus: HTMLElement | null }
export const MENU_CONTEXT = Symbol('sideb-menu');

export function songFromHome(item: HomeItemDto): SongDto {
  item = normalizeHomeSongCard(item);
  return { contentRating:contentRating(item), videoId: item.id, title: item.title, artists: item.artists ?? item.subtitle ?? '',
    thumbnail: item.thumbnail, duration: item.duration, album: item.album, albumId: item.albumId,
    artistId: item.artistId, artistRuns: item.artistRuns.map(run => ({ ...run })), isVideo: item.kind === 'video' };
}
export function songFromQueue(item: QueueEntryDto | Omit<QueueEntryDto, 'entryId'>): SongDto {
  return { contentRating:contentRating(item), videoId: item.videoId, title: item.title, artists: item.artists, thumbnail: item.thumbnail,
    duration: item.duration == null ? null : String(Math.floor(item.duration / 60)) + ':' + String(Math.floor(item.duration % 60)).padStart(2, '0'),
    album: item.album ?? null, albumId: item.albumId ?? null, artistId: item.artistId ?? null,
    artistRuns: item.artistRuns?.map(run => ({ ...run })) ?? [], isVideo: false, isUpload:item.isUpload ?? false };
}
export function targetFromCard(card: BrowseCardDto): MenuTarget | null {
  card = normalizeHomeSongCard(card);
  if (card.kind === 'song' || card.kind === 'video') return { kind: 'song', song: {
    ...card, videoId: card.id, title: card.title, artists: card.artists ?? card.subtitle ?? '', thumbnail: card.thumbnail,
    duration: card.duration, album: card.album ?? null, albumId: card.albumId ?? null, artistId: card.artistId ?? null,
    artistRuns: card.artistRuns?.map(run => ({ ...run })) ?? [], isVideo: card.kind === 'video',
  } };
  if (card.kind === 'album' || card.kind === 'artist' || card.kind === 'playlist') return { kind: card.kind, card };
  if (card.kind === 'mix' || card.id.startsWith('RD')) return { kind: 'playlist', card };
  return null;
}
