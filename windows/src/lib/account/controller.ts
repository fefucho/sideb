import type { BrowseCardDto } from '../types';
import type { AccountSongDto as SongDto, AccountPlaylistDto as PlaylistDetailDto } from './types';
import { insertAheadPage, locateTail, trackTail, type AheadPage, type TrackSpan } from '../detail/aheadPages';

export type LibraryTab = 'all' | 'songs' | 'playlists' | 'albums' | 'artists';
type Channel = Exclude<LibraryTab, 'all'> | 'history' | 'likes';
type SongPage = { items: SongDto[]; continuation: string | null; nextRow?: number | null };
const PAGE_ROWS = 100, ROWS_BEFORE = 20, ROWS_AHEAD = 40;
/** Requests for places already left behind do not hold back the one where scrolling stopped. */
const PARALLEL_PAGES = 6, AUTOMATIC_RETRIES = 8;
type HistoryGroup = { title: string; items: SongDto[] };
export type AccountRpc = <T>(command: string, args?: Record<string, unknown>) => Promise<T>;
export interface AccountData {
  loggedIn: boolean; tab: LibraryTab;
  songs: SongDto[]; playlists: BrowseCardDto[]; albums: BrowseCardDto[]; originalAlbums: BrowseCardDto[]; artists: BrowseCardDto[];
  history: HistoryGroup[]; songContinuation: string | null;
  /** What follows `playlist.items`: places for the songs nobody looked at yet, and the pages already read out of order. */
  playlistTail: TrackSpan<SongDto>[];
  playlist: PlaylistDetailDto | null; playlistLoading: boolean; playlistLoadingMore: boolean; playlistError: string | null;
  loadingMore: boolean; loading: Record<Channel, boolean>; errors: Record<Channel, string | null>;
  likedIds: Set<string>; pendingIds: Set<string>; actionError: string | null;
}
export type AccountNavigationSnapshot = Pick<AccountData, 'tab' | 'playlist' | 'playlistLoading' | 'playlistError'>;
export function emptyAccountData(loggedIn = false): AccountData {
  return { loggedIn, tab: 'all', songs: [], playlists: [], albums: [], originalAlbums: [], artists: [], history: [],
    songContinuation: null, playlistTail: [], playlist: null, playlistLoading: false, playlistLoadingMore: false,
    playlistError: null, loadingMore: false,
    loading: { songs: false, playlists: false, albums: false, artists: false, history: false, likes: false },
    errors: { songs: null, playlists: null, albums: null, artists: null, history: null, likes: null },
    likedIds: new Set(), pendingIds: new Set(), actionError: null };
}
function message(error: unknown, fallback: string) {
  return error && typeof error === 'object' && 'message' in error && typeof error.message === 'string' ? error.message : fallback;
}
/** Preserve repeat tracks in playlists; only occurrence IDs identify duplicate entries. */
export function appendSongs(existing: SongDto[], incoming: SongDto[]) {
  const seen = new Set(existing.flatMap(song => song.setVideoId ? [song.setVideoId] : []));
  return [...existing, ...incoming.filter(song => {
    if (!song.setVideoId) return true;
    if (seen.has(song.setVideoId)) return false;
    seen.add(song.setVideoId); return true;
  })];
}

/** One account boundary shared by sidebar, collection screens and current-song actions. */
export class AccountController {
  private data = emptyAccountData();
  private generation = 0;
  private loadedChannels = new Set<Channel>();
  private requests = new Map<string, number>();
  private usedSongTokens = new Set<string>();
  private usedPlaylistTokens = new Set<string>();
  private aheadPages: AheadPage<SongDto>[] = [];
  private aheadRequests = new Set<number>();
  /** The last rows looked at: every request that ends, well or badly, checks again whether something is missing there. */
  private visibleRows: [number, number] | null = null;
  private aheadFailures = 0;
  private aheadRetry: ReturnType<typeof setTimeout> | null = null;
  /** Wait before asking again for what failed. Tests shorten it. */
  retryDelay = 600;
  private tailSource: { playlist: PlaylistDetailDto | null; pages: AheadPage<SongDto>[] } = { playlist: null, pages: [] };
  private likedPlaylist: PlaylistDetailDto | null = null;
  private likesLoaded = false;
  private likesHydration: Promise<void> | null = null;
  private completePlaylists = new Map<string, SongDto[]>();
  private playlistCatalogEpochs = new Map<string, number>();
  private catalogRevision = 0;
  private historyOccurrence = 0;
  private pendingHistoryListens: SongDto[] | null = null;
  private likeOverrides = new Map<string, boolean>();
  private hydratedLikedIds = new Set<string>();
  private savedOverrides = new Map<string, { value: boolean }>();
  private playlistLibraryOverrides = new Map<string, boolean>();
  private published: (data: AccountData) => void;
  constructor(private rpc: AccountRpc, publish: (data: AccountData) => void) { this.published = publish; }
  captureNavigation(): AccountNavigationSnapshot {
    return { tab: this.data.tab, playlist: this.data.playlist ? { ...this.data.playlist, items: this.data.playlist.items.map(item => ({ ...item })) } : null,
      playlistLoading: this.data.playlistLoading, playlistError: this.data.playlistError };
  }
  restoreNavigation(snapshot: AccountNavigationSnapshot) {
    this.ticket('playlist');
    this.data.tab = snapshot.tab;
    const playlist = snapshot.playlist?.id.replace(/^VL/, '') === 'LM'
      ? this.likedPlaylist ?? snapshot.playlist : snapshot.playlist;
    this.data.playlist = playlist ? { ...playlist, inLibrary: this.playlistLibraryOverrides.get(playlist.id.replace(/^VL/, '')) ?? playlist.inLibrary, items: playlist.items
      .filter(item => playlist.id.replace(/^VL/, '') !== 'LM' || this.likeOverrides.get(item.videoId) !== false)
      .map(item => this.projectSaved({ ...item })) } : null;
    this.data.playlistLoading = false;
    this.data.playlistLoadingMore = false;
    this.data.playlistError = snapshot.playlistError;
    this.usedPlaylistTokens.clear(); this.forgetAheadPages();
    this.emit();
  }
  invalidatePlaylist() {
    this.ticket('playlist');
    this.data.playlistLoading = false;
    this.data.playlistLoadingMore = false;
    this.emit();
  }
  /** A removed song also shifts the rows that are still missing. */
  private dropFromPlaylist(videoId: string) {
    const playlist = this.data.playlist!, items = playlist.items.filter(item => item.videoId !== videoId), removed = playlist.items.length - items.length;
    const shift = (row?: number | null) => row == null ? row : Math.max(0, row - removed);
    this.data.playlist = { ...playlist, items, trackCount: shift(playlist.trackCount), nextRow: shift(playlist.nextRow) };
    this.forgetAheadPages();
  }
  private forgetAheadPages() {
    this.aheadPages = []; this.aheadRequests.clear(); this.visibleRows = null; this.aheadFailures = 0;
    if (this.aheadRetry) clearTimeout(this.aheadRetry); this.aheadRetry = null;
  }
  /** Rows between what is loaded and what the playlist announces, while part of it is missing. */
  private playlistExtent() {
    const playlist = this.data.playlist;
    if (!playlist?.continuation || playlist.nextRow == null || playlist.trackCount == null || playlist.trackCount <= playlist.nextRow) return null;
    return { row: playlist.nextRow, total: playlist.trackCount };
  }
  private refreshTail() {
    if (this.tailSource.playlist === this.data.playlist && this.tailSource.pages === this.aheadPages) return;
    this.tailSource = { playlist: this.data.playlist, pages: this.aheadPages };
    const extent = this.playlistExtent();
    this.data.playlistTail = extent ? trackTail(this.aheadPages, extent.row, extent.total, this.data.playlist?.items.at(-1)) : [];
  }
  private emit() { this.refreshTail(); this.published({ ...this.data, loading: { ...this.data.loading }, errors: { ...this.data.errors }, likedIds: new Set(this.data.likedIds), pendingIds: new Set(this.data.pendingIds) }); }
  private ticket(key: string) {
    const generation = this.generation;
    const revision = (this.requests.get(key) ?? 0) + 1; this.requests.set(key, revision);
    return () => generation === this.generation && revision === this.requests.get(key) && this.data.loggedIn;
  }
  reset(loggedIn: boolean) {
    ++this.generation; this.loadedChannels.clear(); this.requests.clear(); this.usedSongTokens.clear(); this.usedPlaylistTokens.clear();
    this.pendingHistoryListens = null;
    this.playlistCatalogEpochs.clear();
    this.likeOverrides.clear(); this.hydratedLikedIds.clear(); this.savedOverrides.clear(); this.playlistLibraryOverrides.clear(); this.likesLoaded = false; this.likedPlaylist = null;
    this.likesHydration = null; this.invalidateCatalog(); this.forgetAheadPages();
    this.data = emptyAccountData(loggedIn); this.emit();
  }
  setTab(tab: LibraryTab) {
    this.data.tab = tab; this.emit();
    const required: Channel[] = tab === 'all' ? ['playlists','albums','artists'] : [tab];
    if (required.some(channel => !this.loadedChannels.has(channel) && !this.data.loading[channel])) void this.load(tab);
  }
  async refreshPlaylist(id: string) {
    this.invalidateCatalog();
    if (id === 'LM') {
      this.likedPlaylist = null; this.likesLoaded = false;
      this.likeOverrides = new Map([...this.likeOverrides].filter(([id]) => this.data.pendingIds.has(id)));
      this.ticket('likes'); this.likesHydration = null; this.data.loading.likes = false;
    }
    await this.openPlaylist(id);
    if (id === 'LM') await this.hydrateLikes();
  }
  async initialize() { if (this.data.loggedIn) await Promise.allSettled([this.load('playlists'), this.load('albums'), this.load('artists'), this.hydrateLikes()]); }
  async load(channel: LibraryTab | 'history') {
    if (!this.data.loggedIn) return;
    if (channel === 'all') { await Promise.allSettled([this.load('playlists'), this.load('albums'), this.load('artists')]); return; }
    let completed = false;
    const historyListens: SongDto[] | null = channel === 'history' ? [] : null;
    if (historyListens) this.pendingHistoryListens = historyListens;
    const valid = this.ticket(channel); this.data.loading[channel] = true; this.data.errors[channel] = null;
    if (channel === 'songs') this.data.loadingMore = false;
    this.emit();
    try {
      if (channel === 'songs') {
        const result = await this.rpc<SongPage>('get_library_songs');
        if (valid()) {
          const target = Math.max(100, this.data.songs.length);
          this.data.songs = result.items.map(song => this.projectSaved(song)); this.data.songContinuation = result.continuation; this.usedSongTokens.clear();
          // Bounded preload; errors keep the accepted prefix and retry token.
          for (let page = 0; this.data.songs.length < target && this.data.songContinuation && page < 10; page++) {
            this.emit(); const token = this.data.songContinuation;
            try {
              const next = await this.rpc<SongPage>('get_playlist_continuation', { token });
              if (!valid()) return;
              this.usedSongTokens.add(token); this.data.songs = appendSongs(this.data.songs, next.items.map(song => this.projectSaved(song)));
              this.data.songContinuation = next.continuation && !this.usedSongTokens.has(next.continuation) ? next.continuation : null;
            } catch (error) { if (valid()) this.data.errors.songs = message(error, 'No se pudieron cargar más canciones.'); break; }
          }
        }
      } else if (channel === 'history') {
        const result = await this.rpc<HistoryGroup[]>('get_history');
        if (valid()) {
          const groups: HistoryGroup[] = result.map(group => ({ ...group, items: group.items.map(song => ({ ...this.projectSaved(song),
            historyOccurrenceId: song.historyOccurrenceId ?? `history:${this.generation}:${++this.historyOccurrence}` })) }));
          const known = new Set(groups.flatMap(group => group.items.flatMap(song => song.historyOccurrenceId ? [song.historyOccurrenceId] : [])));
          // Provider history has no durable listen identifier. Retain every accepted
          // local listen; only an exact occurrence ID can prove it is already present.
          const later = historyListens!.filter(song => !song.historyOccurrenceId || !known.has(song.historyOccurrenceId));
          const today = groups.findIndex(group => /^(hoy|today)$/i.test(group.title.trim()));
          if (later.length && today >= 0) groups[today] = { ...groups[today], items: [...later, ...groups[today].items] };
          else if (later.length) groups.unshift({ title: 'Today', items: later });
          this.data.history = groups;
        }
      } else {
        const result = await this.rpc<BrowseCardDto[]>(`get_library_${channel}`); if (valid()) {
          if (channel === 'albums') {
            this.data.originalAlbums = result;
            this.data.albums = result.map((card,index)=>({card,index})).sort((a,b)=>a.card.title.localeCompare(b.card.title,undefined,{sensitivity:'base',numeric:true}) || a.index-b.index).map(item=>item.card);
          } else this.data[channel] = result;
        }
      }
      completed = true;
    } catch (error) { if (valid()) this.data.errors[channel] = message(error, 'No se pudo cargar tu colección.'); }
    finally {
      if (historyListens && this.pendingHistoryListens === historyListens) this.pendingHistoryListens = null;
      if (valid()) { if (completed) this.loadedChannels.add(channel); this.data.loading[channel] = false; this.emit(); }
    }
  }
  async loadMoreSongs() {
    const token = this.data.songContinuation;
    if (!this.data.loggedIn || !token || this.data.loadingMore || this.data.loading.songs || this.usedSongTokens.has(token)) return;
    const valid = this.ticket('songs'); this.data.loadingMore = true; this.data.errors.songs = null; this.emit();
    try {
      const page = await this.rpc<SongPage>('get_playlist_continuation', { token });
      if (valid()) {
        this.usedSongTokens.add(token); this.data.songs = appendSongs(this.data.songs, page.items.map(song => this.projectSaved(song)));
        this.data.songContinuation = page.continuation && !this.usedSongTokens.has(page.continuation) ? page.continuation : null;
      }
    } catch (error) { if (valid()) this.data.errors.songs = message(error, 'No se pudieron cargar más canciones.'); }
    finally { if (valid()) { this.data.loadingMore = false; this.emit(); } }
  }
  async hydrateLikes() {
    if (!this.data.loggedIn || this.likesLoaded) return;
    if (this.likesHydration) return this.likesHydration;
    const hydration = this.loadLikes();
    this.likesHydration = hydration;
    try { await hydration; }
    finally { if (this.likesHydration === hydration) this.likesHydration = null; }
  }
  private invalidateCatalog() { ++this.catalogRevision; this.completePlaylists.clear(); }
  private cachePlaylist(id: string, items: SongDto[]) {
    if (this.completePlaylists.size >= 20) this.completePlaylists.delete(this.completePlaylists.keys().next().value!);
    this.completePlaylists.set(id, items);
  }
  private async loadLikes() {
    const catalogRevision = this.catalogRevision;
    const catalogEpoch = this.playlistCatalogEpochs.get('LM') ?? 0;
    const valid = this.ticket('likes'); this.data.loading.likes = true; this.data.errors.likes = null; this.emit();
    try {
      const current = this.data.playlist;
      const playlist = this.likedPlaylist ?? (current?.id.replace(/^VL/, '') === 'LM' ? current : null)
        ?? await this.rpc<PlaylistDetailDto>('get_playlist', { playlistId: 'LM' });
      if (!valid()) return;
      this.likedPlaylist = playlist;
      let items = appendSongs([], playlist.items);
      const ids = new Set(playlist.items.map(song => song.videoId));
      const publishIds = () => {
        this.hydratedLikedIds = new Set(ids);
        const next = new Set(ids);
        for (const [id, liked] of this.likeOverrides) { if (liked) next.add(id); else next.delete(id); }
        this.data.likedIds = next; this.emit();
      };
      publishIds();
      let token = playlist.continuation; const used = new Set<string>();
      // Hydrate all pages: an unloaded older like must not appear unliked in another view.
      while (token && !used.has(token) && valid()) {
        used.add(token);
        const page = await this.rpc<SongPage>('get_playlist_continuation', { token });
        if (!valid()) return;
        items = appendSongs(items, page.items);
        for (const song of page.items) ids.add(song.videoId);
        publishIds();
        token = page.continuation;
      }
      if (valid()) {
        if (token) throw new Error('No se pudo completar Tus Me Gusta: el proveedor repitió una página.');
        for (const [id, liked] of this.likeOverrides) { if (liked) ids.add(id); else ids.delete(id); }
        this.data.likedIds = ids; this.likesLoaded = true;
        if (catalogRevision === this.catalogRevision && catalogEpoch === (this.playlistCatalogEpochs.get('LM') ?? 0)) this.cachePlaylist('LM', items);
      }
    } catch (error) { if (valid()) this.data.errors.likes = message(error, 'No se pudieron cargar tus Me Gusta.'); }
    finally { if (valid()) { this.data.loading.likes = false; this.emit(); } }
  }
  async openPlaylist(id: string) {
    const libraryKey = id.replace(/^VL/, '');
    const libraryAtRequest = this.playlistLibraryOverrides.get(libraryKey);
    const libraryPending = this.data.pendingIds.has(`playlist:${libraryKey}`);
    this.ticket('playlist');
    this.data.playlist = null; this.data.playlistLoading = true; this.data.playlistError = null;
    this.data.playlistLoadingMore = false; this.usedPlaylistTokens.clear(); this.forgetAheadPages(); this.emit();
    if (!this.data.loggedIn && id === 'LM') { this.data.playlistLoading = false; this.emit(); return; }
    // Public playlists also work as guest; generation and request still guard the result.
    const generation = this.generation; const revision = this.requests.get('playlist');
    const same = () => generation === this.generation && revision === this.requests.get('playlist');
    try {
      const cachedLikes = id === 'LM' ? this.likedPlaylist : null;
      const playlist = cachedLikes ?? await this.rpc<PlaylistDetailDto>('get_playlist', { playlistId: id });
      if (same()) {
        // Reopening accepts a fresh source order; an earlier completed queue is no longer authoritative.
        if (!cachedLikes) {
          const key = id.trim().replace(/^VL/, '');
          this.completePlaylists.delete(key);
          this.playlistCatalogEpochs.set(key, (this.playlistCatalogEpochs.get(key) ?? 0) + 1);
        }
        if (!libraryPending && !this.data.pendingIds.has(`playlist:${libraryKey}`) && this.playlistLibraryOverrides.get(libraryKey) === libraryAtRequest) this.playlistLibraryOverrides.delete(libraryKey);
        this.data.playlist = { ...playlist, inLibrary: this.playlistLibraryOverrides.get(libraryKey) ?? playlist.inLibrary, items: playlist.items.map(song => this.projectSaved(song)) };
        if (id === 'LM') { for (const song of playlist.items) { this.hydratedLikedIds.add(song.videoId); if (this.likeOverrides.get(song.videoId) !== false) this.data.likedIds.add(song.videoId); } }
      }
    } catch (error) { if (same()) this.data.playlistError = message(error, 'No se pudo cargar la playlist.'); }
    finally { if (same()) { this.data.playlistLoading = false; this.emit(); } }
  }
  async loadMorePlaylist() {
    const playlist = this.data.playlist; const token = playlist?.continuation;
    if (!playlist || !token || this.data.playlistLoadingMore || this.usedPlaylistTokens.has(token)) return;
    const generation = this.generation; const revision = this.requests.get('playlist');
    const same = () => generation === this.generation && revision === this.requests.get('playlist') && this.data.playlist?.id === playlist.id;
    this.data.playlistLoadingMore = true; this.data.playlistError = null; this.emit();
    try {
      const page = await this.rpc<SongPage>('get_playlist_continuation', { token });
      if (same()) {
        this.usedPlaylistTokens.add(token);
        this.data.playlist = { ...this.data.playlist!, items: appendSongs(this.data.playlist!.items, page.items.map(song => this.projectSaved(song))), continuation: page.continuation && !this.usedPlaylistTokens.has(page.continuation) ? page.continuation : null, nextRow: page.nextRow ?? null };
        if (playlist.id === 'LM') for (const song of page.items) { this.hydratedLikedIds.add(song.videoId); if (this.likeOverrides.get(song.videoId) !== false) this.data.likedIds.add(song.videoId); }
      }
    } catch (error) { if (same()) this.data.playlistError = message(error, 'No se pudieron cargar más canciones.'); }
    finally { if (same()) { this.data.playlistLoadingMore = false; this.emit(); } }
  }
  /**
   * Songs missing on screen. If they follow what is loaded it is the usual next page; otherwise only the page being
   * looked at is requested. The rest of the list is read when something needs it: playing, shuffling, searching or sorting.
   */
  async loadVisiblePlaylist(first: number, last: number) {
    this.visibleRows = [first, last];
    await this.loadMissingRows();
  }
  /** A request failed: insist on its own, further and further apart, while that place is still being looked at. */
  private retryMissingRows() {
    this.aheadFailures++;
    if (this.aheadRetry || this.aheadFailures > AUTOMATIC_RETRIES) return;
    this.aheadRetry = setTimeout(() => { this.aheadRetry = null; void this.loadMissingRows(); }, this.retryDelay * 2 ** Math.min(this.aheadFailures - 1, 3));
  }
  private async loadMissingRows(): Promise<void> {
    const playlist = this.data.playlist, extent = this.playlistExtent();
    if (this.aheadRetry || !this.visibleRows || !playlist?.continuation || !extent) return;
    const complete = this.completePlaylists.get(playlist.id.replace(/^VL/, ''));
    if (complete) {
      this.data.playlist = { ...playlist, items: complete.map(song => this.projectSaved(song)), continuation: null };
      this.forgetAheadPages(); this.emit(); return;
    }
    const tail = trackTail(this.aheadPages, extent.row, extent.total, playlist.items.at(-1));
    // First what is on screen, then what follows it, so it is already there when scrolling on.
    let missing: { row: number; from: number } | null = null;
    for (let index = Math.max(this.visibleRows[0], playlist.items.length); index < this.visibleRows[1] + ROWS_AHEAD && !missing; index++) {
      const found = locateTail(tail, index - playlist.items.length);
      if (!found || found.span.items) continue;
      const row = found.span.row + found.offset;
      if (![...this.aheadRequests].some(start => start <= row && row < start + PAGE_ROWS)) missing = { row, from: found.span.row };
    }
    if (!missing) return;
    const { row, from } = missing;
    const generation = this.generation, revision = this.requests.get('playlist'), requests = this.aheadRequests;
    const same = () => generation === this.generation && revision === this.requests.get('playlist') && this.data.playlist?.id === playlist.id;
    if (row - extent.row < PAGE_ROWS) {
      // The page already on its way checks again when it arrives.
      if (this.data.playlistLoadingMore) return;
      await this.loadMorePlaylist();
      if (!same()) return;
      if (this.data.playlistError) this.retryMissingRows();
      else if (this.data.playlist?.continuation !== playlist.continuation) { this.aheadFailures = 0; await this.loadMissingRows(); }
      return;
    }
    // A few rows before, so scrolling back a little does not show a hole again.
    const start = Math.max(from, row - ROWS_BEFORE);
    if (requests.size >= PARALLEL_PAGES) return;
    requests.add(start);
    let page: SongPage | null = null;
    try { page = await this.rpc<SongPage | null>('get_playlist_page_at', { token: playlist.continuation, row: start }); } catch { /* asked again below */ }
    if (!same()) return;
    requests.delete(start);
    if (!page?.items.length) { this.retryMissingRows(); return; }
    this.aheadFailures = 0;
    this.aheadPages = insertAheadPage(this.aheadPages, { start, next: page.nextRow ?? Math.max(extent.total, start + page.items.length), items: page.items.map(song => this.projectSaved(song)) });
    this.emit();
    await this.loadMissingRows();
  }
  private async mutate(key: string, action: () => Promise<unknown>, commit: () => void, optimistic?: () => (() => void)) {
    if (!this.data.loggedIn || this.data.pendingIds.has(key)) return false;
    const generation = this.generation; this.data.pendingIds.add(key); this.data.actionError = null;
    let rollback: (() => void) | undefined;
    try { rollback = optimistic?.(); this.emit(); await action(); if (generation !== this.generation) return false; commit(); return true; }
    catch (error) { if (generation === this.generation) { rollback?.(); this.data.actionError = message(error, 'No se pudo guardar el cambio.'); } return false; }
    finally { if (generation === this.generation) { this.data.pendingIds.delete(key); this.emit(); } }
  }
  /** Share pending/rollback/session guards with album and artist detail actions. */
  async feedback(key: string, action: () => Promise<unknown>, apply: () => void, rollback: () => void) {
    return this.mutate(key, action, () => {}, () => { apply(); return rollback; });
  }
  async toggleLike(song: Pick<SongDto, 'videoId'>) {
    const generation = this.generation;
    if (!this.data.loggedIn || this.data.pendingIds.has(song.videoId)) return;
    // Send the intent shown by the heart immediately, including during hydration.
    const wasLiked = this.data.likedIds.has(song.videoId); const liked = !wasLiked;
    const previousOverride = this.likeOverrides.get(song.videoId);
    const changed = await this.mutate(song.videoId, () => this.rpc('rate_song', { videoId: song.videoId, rating: liked ? 'LIKE' : 'INDIFFERENT' }), () => {
      this.likedPlaylist = null;
      this.invalidateCatalog();
      if (!liked && this.data.playlist?.id === 'LM') this.dropFromPlaylist(song.videoId);
    }, () => {
      this.likeOverrides.set(song.videoId, liked); if (liked) this.data.likedIds.add(song.videoId); else this.data.likedIds.delete(song.videoId);
      return () => {
        if (previousOverride === undefined) this.likeOverrides.delete(song.videoId); else this.likeOverrides.set(song.videoId, previousOverride);
        if (previousOverride ?? (wasLiked || this.hydratedLikedIds.has(song.videoId))) this.data.likedIds.add(song.videoId); else this.data.likedIds.delete(song.videoId);
      };
    });
    if (changed && generation === this.generation && this.data.playlist?.id === 'LM' && liked) void this.openPlaylist('LM');
  }
  async dislike(song: Pick<SongDto, 'videoId'>) {
    const id = song.videoId; const generation = this.generation;
    if (!this.data.loggedIn || this.data.pendingIds.has(id)) return false;
    const wasLiked = this.data.likedIds.has(id);
    const hadOverride = this.likeOverrides.has(id); const previousOverride = this.likeOverrides.get(id);
    this.likeOverrides.set(id, false); this.data.likedIds.delete(id); this.emit();
    const changed = await this.mutate(id, () => this.rpc('rate_song', { videoId: id, rating: 'DISLIKE' }), () => {
      this.likedPlaylist = null;
      this.invalidateCatalog();
      if (this.data.playlist?.id === 'LM') this.dropFromPlaylist(id);
    });
    if (!changed && generation === this.generation) {
      if (hadOverride) this.likeOverrides.set(id, previousOverride!); else this.likeOverrides.delete(id);
      if (wasLiked) this.data.likedIds.add(id); else this.data.likedIds.delete(id);
      this.emit();
    }
    return changed;
  }
  async toggleSaved(song: SongDto) {
    const generation = this.generation;
    const library = song.library; const previous = this.savedOverrides.get(song.videoId);
    const wasSaved = previous?.value ?? library?.inLibrary ?? false;
    const token = wasSaved ? library?.removeToken : library?.addToken;
    if (!token) return;
    const saved = !wasSaved; const override = { value: saved };
    const changed = await this.mutate(song.videoId, () => this.rpc('apply_song_library_action', { token }), () => {}, () => {
      this.savedOverrides.set(song.videoId, override); this.patchSaved(song.videoId, saved, library!);
      return () => {
        if (previous) this.savedOverrides.set(song.videoId, previous); else this.savedOverrides.delete(song.videoId);
        this.patchSaved(song.videoId, wasSaved, library!);
      };
    });
    if (changed && generation === this.generation) void this.load('songs').then(() => {
      if (generation === this.generation && this.savedOverrides.get(song.videoId) === override) this.savedOverrides.delete(song.videoId);
    });
  }
  private projectSaved(song: SongDto): SongDto {
    const override = this.savedOverrides.get(song.videoId);
    return override && song.library ? { ...song, library: { ...song.library, inLibrary: override.value } } : song;
  }
  private patchSaved(id: string, saved: boolean, library: NonNullable<SongDto['library']>) {
    const update = (item: SongDto) => item.videoId === id ? { ...item, library: { ...(item.library ?? library), inLibrary: saved } } : item;
    this.data.songs = this.data.songs.map(update);
    if (this.data.playlist) this.data.playlist = { ...this.data.playlist, items: this.data.playlist.items.map(update) };
    if (this.aheadPages.length) this.aheadPages = this.aheadPages.map(page => ({ ...page, items: page.items.map(update) }));
    this.data.history = this.data.history.map(group => ({ ...group, items: group.items.map(update) }));
  }
  async togglePlaylistLibrary(playlist = this.data.playlist) {
    if (!playlist || playlist.id.replace(/^VL/, '') === 'LM' || playlist.owned) return;
    const generation = this.generation; const id = playlist.id.replace(/^VL/, '');
    const previous = this.playlistLibraryOverrides.get(id);
    const changed = await this.mutate(`playlist:${id}`, () => this.rpc('toggle_album_library', { playlistId: playlist.id, save: !playlist.inLibrary }), () => {}, () => {
      this.playlistLibraryOverrides.set(id, !playlist.inLibrary);
      if (this.data.playlist?.id.replace(/^VL/, '') === id) this.data.playlist = { ...this.data.playlist, inLibrary: !playlist.inLibrary };
      return () => {
        if (previous === undefined) this.playlistLibraryOverrides.delete(id); else this.playlistLibraryOverrides.set(id, previous);
        if (this.data.playlist?.id.replace(/^VL/, '') === id) this.data.playlist = { ...this.data.playlist, inLibrary: playlist.inLibrary };
      };
    });
    if (changed && generation === this.generation) void this.load('playlists');
  }
  async createPlaylist(title: string, description: string, privacy = 'PRIVATE'): Promise<string> {
    if (!this.data.loggedIn) throw new Error('Iniciá sesión para crear una playlist.');
    const generation = this.generation;
    const id = await this.rpc<string>('create_playlist', { title, description, privacy });
    if (generation === this.generation) await this.load('playlists');
    return id;
  }

  private playlistMutationKey(id: string) { return `playlist:${id}`; }

  private async runPlaylistMutation(id: string, command: string, args: Record<string, unknown>, refresh = true) {
    if (!this.data.loggedIn) throw new Error('Iniciá sesión para modificar esta playlist.');
    const key = this.playlistMutationKey(id);
    if (this.data.pendingIds.has(key)) throw new Error('Ya hay un cambio en curso para esta playlist.');
    const generation = this.generation;
    const playlistRevision = this.requests.get('playlist');
    this.data.pendingIds.add(key); this.data.actionError = null; this.emit();
    try {
      await this.rpc<void>(command, args);
      if (generation !== this.generation || !this.data.loggedIn) return;
      this.invalidateCatalog();
      if (refresh && this.data.playlist?.id === id && playlistRevision === this.requests.get('playlist')) await this.openPlaylist(id);
      if (generation === this.generation) await this.load('playlists');
    } catch (error) {
      if (generation === this.generation) {
        const text = message(error, 'No se pudo guardar el cambio de la playlist.');
        this.data.actionError = text; this.emit(); throw new Error(text);
      }
      throw error;
    } finally {
      if (generation === this.generation) { this.data.pendingIds.delete(key); this.emit(); }
    }
  }

  /** Resolve every playlist page for playback; never return a truncated queue on failure. */
  async resolvePlaylistTracks(id: string, valid?: () => boolean, survivesNavigation = false): Promise<SongDto[]> {
    const normalizedId = id.trim();
    const protectedId = normalizedId.startsWith('VL') ? normalizedId.slice(2) : normalizedId;
    const catalogEpoch = this.playlistCatalogEpochs.get(protectedId) ?? 0;
    if (!this.data.loggedIn && protectedId === 'LM') throw new Error('Iniciá sesión para reproducir Tus Me Gusta.');
    const generation = this.generation;
    const catalogRevision = this.catalogRevision;
    const revision = (this.requests.get('resolve-playlist') ?? 0) + 1;
    this.requests.set('resolve-playlist', revision);
    const playlistRevision = this.requests.get('playlist');
    const isValid = () => generation === this.generation
      && catalogRevision === this.catalogRevision
      && revision === this.requests.get('resolve-playlist')
      && (survivesNavigation || playlistRevision === this.requests.get('playlist'))
      && (!valid || valid());
    const stop = () => [] as SongDto[];
    try {
      if (protectedId === 'LM' && this.likesHydration) await this.likesHydration;
      if (!isValid()) return stop();
      const cached = this.completePlaylists.get(protectedId);
      if (cached) return [...cached];
      const current = this.data.playlist;
      const currentId = current?.id.replace(/^VL/, '');
      const first = current && currentId === protectedId ? current
        : protectedId === 'LM' && this.likedPlaylist ? this.likedPlaylist
        : await this.rpc<PlaylistDetailDto>('get_playlist', { playlistId: id });
      if (!isValid()) return stop();
      let items = appendSongs([], first.items);
      let token = first.continuation;
      const seen = new Set<string>();
      while (token) {
        if (!isValid()) return stop();
        if (seen.has(token)) throw new Error('No se pudo completar la playlist: el proveedor repitió una página.');
        seen.add(token);
        // With the announced total the core reads several pages at a time; order and contract are the same.
        const page: SongPage = first.trackCount != null
          ? await this.rpc<SongPage>('get_playlist_rest', { token, trackCount: first.trackCount })
          : await this.rpc<SongPage>('get_playlist_continuation', { token });
        if (!isValid()) return stop();
        items = appendSongs(items, page.items);
        token = page.continuation;
      }
      if (!isValid()) return stop();
      // Explicit playback may survive navigation and keep its captured source.
      // A newer provider page owns the cache even when that playback remains valid.
      if (catalogEpoch === (this.playlistCatalogEpochs.get(protectedId) ?? 0)) this.cachePlaylist(protectedId, items);
      return [...items];
    } catch (error) {
      if (!isValid()) return stop();
      throw error;
    }
  }

  async completeVisiblePlaylist() {
    const playlist = this.data.playlist;
    if (!playlist?.continuation || this.data.playlistLoadingMore) return;
    const generation = this.generation, revision = this.requests.get('playlist');
    const valid = () => generation === this.generation && revision === this.requests.get('playlist') && this.data.playlist?.id === playlist.id;
    this.data.playlistLoadingMore = true; this.data.playlistError = null; this.emit();
    try {
      const tracks = await this.resolvePlaylistTracks(playlist.id, valid);
      if (valid() && tracks.length) this.data.playlist = { ...this.data.playlist!, items: tracks, continuation: null };
      if (valid()) this.forgetAheadPages();
    } catch(error) { if(valid()) this.data.playlistError = message(error, 'No se pudo completar la playlist.'); throw error; }
    finally { if(valid()) { this.data.playlistLoadingMore = false; this.emit(); } }
  }

  /** One event per accepted playback attempt; never dedupe separate listens by videoId. */
  recordPlayback(song: SongDto) {
    if (!this.data.loggedIn) return;
    const occurrence = { ...song, historyOccurrenceId: `history:${this.generation}:${++this.historyOccurrence}` };
    this.pendingHistoryListens?.unshift(occurrence);
    const today = this.data.history.findIndex(group => /^(hoy|today)$/i.test(group.title.trim()));
    if (today >= 0) this.data.history = this.data.history.map((group,index) => index === today ? { ...group, items:[occurrence,...group.items] } : group);
    else this.data.history = [{title:'Today',items:[occurrence]},...this.data.history];
    this.emit();
  }

  editPlaylistDetails(id: string, details: { name: string; description: string; privacy: string }) {
    return this.runPlaylistMutation(id, 'edit_playlist_details', {
      playlistId: id, name: details.name, description: details.description, privacy: details.privacy,
    });
  }
  deletePlaylist(id: string) {
    return this.runPlaylistMutation(id, 'delete_playlist', { playlistId: id }, false);
  }
  setPlaylistSort(id: string, sort: string) {
    return this.runPlaylistMutation(id, 'set_playlist_sort', { playlistId: id, sort });
  }
  addToPlaylist(id: string, song: SongDto) {
    return this.runPlaylistMutation(id, 'add_to_playlist', { playlistId: id, videoId: song.videoId });
  }
  /**
   * Adds several songs one after the other (the provider has no batch command). A song that fails does not stop the
   * rest: the ones left out are returned so they can be shown and retried.
   */
  async addSongsToPlaylist(id: string, songs: SongDto[], onProgress?: (done: number) => void): Promise<SongDto[]> {
    if (!this.data.loggedIn) throw new Error('Iniciá sesión para modificar esta playlist.');
    if (!songs.length) return [];
    const key = this.playlistMutationKey(id);
    if (this.data.pendingIds.has(key)) throw new Error('Ya hay un cambio en curso para esta playlist.');
    const generation = this.generation;
    this.data.pendingIds.add(key); this.data.actionError = null; this.emit();
    const failed: SongDto[] = [];
    try {
      for (const [index, song] of songs.entries()) {
        try { await this.rpc<void>('add_to_playlist', { playlistId: id, videoId: song.videoId }); }
        catch { failed.push(song); }
        if (generation !== this.generation) throw new Error('La sesión cambió durante la operación.');
        onProgress?.(index + 1);
      }
      this.invalidateCatalog();
      await this.load('playlists');
      return failed;
    } finally {
      if (generation === this.generation) { this.data.pendingIds.delete(key); this.emit(); }
    }
  }
  /** First page of Tus Me Gusta when it is already loaded; never asks for it. */
  likedSongs(): SongDto[] { return this.likedPlaylist?.items ?? []; }
  removeFromPlaylist(id: string, song: SongDto) {
    if (!song.setVideoId) return Promise.reject(new Error('No se pudo identificar esta canción dentro de la playlist.'));
    return this.runPlaylistMutation(id, 'remove_from_playlist', { playlistId: id, videoId: song.videoId, setVideoId: song.setVideoId });
  }
  movePlaylistTrack(id: string, setVideoId: string, successorSetVideoId: string | null) {
    if (!setVideoId) return Promise.reject(new Error('No se pudo identificar esta canción dentro de la playlist.'));
    return this.runPlaylistMutation(id, 'move_playlist_track', { playlistId: id, setVideoId, successorSetVideoId });
  }
}
