import type { AlbumDetailDto, ArtistDetailDto, PlaylistDetailDto, SearchNextDto, SongDto } from '../types';
import type { MenuAction, MenuOrigin, MenuTarget } from './types';
import { albumTrackWithCredit } from '../detail/metadata';

export interface MenuExecutorPorts {
  rpc: <T>(command: string, args?: Record<string, unknown>) => Promise<T>;
  // Source cards survive navigation; later playback/account intent still invalidates every load.
  begin: (playIntent: boolean, origin?: MenuOrigin) => () => boolean;
  resolvePlaylist: (id: string, valid: () => boolean, origin?: MenuOrigin) => Promise<SongDto[]>;
  play: (songs: SongDto[], source: { kind: string; id: string; title: string }, shuffle: boolean, artwork: string | null) => Promise<void>;
  radio: (song: SongDto) => Promise<void>;
  sourceRadio?: (songs:SongDto[],source:{kind:string;id:string;title:string},playlistId:string,continuation?:string|null)=>Promise<void>;
  playPlaylist?: (playlist:PlaylistDetailDto,valid:()=>boolean)=>Promise<void>;
  enqueue: (songs: SongDto[], position: 'next' | 'end') => Promise<void>;
  removeQueue: (entryId: string) => Promise<void>;
  recommendationAction?: (entryId: string, placement: 'next' | 'end' | 'now' | 'remove', generation: number, session: number) => Promise<unknown>;
  like: (song: SongDto) => Promise<void>;
  dislike?: (song: SongDto) => void | Promise<void>;
  saveSong: (song: SongDto) => Promise<void>;
  addPlaylist: (id: string, song: SongDto) => Promise<void>;
  removePlaylistSong: (id: string, song: SongDto) => Promise<void>;
  sortPlaylist: (id: string, sort: string) => Promise<void>;
  saveCollection: (target: MenuTarget) => Promise<void>;
  subscribe: (artist: ArtistDetailDto) => Promise<void>;
  open: (kind: 'album' | 'artist' | 'playlist', id: string) => void | Promise<void>;
  editPlaylist: (playlist: PlaylistDetailDto) => void;
  deletePlaylist: (playlist: PlaylistDetailDto) => void;
  newPlaylist: (song: SongDto) => void;
  copy: (url: string) => Promise<void>;
}

export class MenuExecutor {
  constructor(private ports: MenuExecutorPorts) {}
  async execute(action: MenuAction, target: MenuTarget, origin: MenuOrigin) {
    const p = this.ports;
    if (action.type === 'player') { origin.player?.find(control => control.id === action.control)?.run(); return; }
    const valid = p.begin(['play', 'shuffle', 'radio'].includes(action.type), origin);
    const id = target.kind === 'song' ? target.song.videoId : target.card.id;
    if (action.type === 'share') {
      const canonical = id.replace(/^VL/, '');
      const url = target.kind === 'song' ? `https://music.youtube.com/watch?v=${encodeURIComponent(id)}`
        : target.kind === 'playlist' ? `https://music.youtube.com/playlist?list=${encodeURIComponent(canonical)}`
        : target.kind === 'album' && target.detail?.playlistId ? `https://music.youtube.com/playlist?list=${encodeURIComponent(target.detail.playlistId.replace(/^VL/, ''))}`
        : `https://music.youtube.com/browse/${encodeURIComponent(id)}`;
      await p.copy(url); return;
    }
    if (action.type === 'open' && target.kind !== 'song') { await p.open(target.kind, id); return; }
    if (action.type === 'open-album' && target.kind === 'song' && target.song.albumId) { await p.open('album', target.song.albumId); return; }
    if (action.type === 'open-artist') {
      const artistId = target.kind === 'song' ? target.song.artistId : target.kind === 'album' ? target.detail?.artistId : null;
      if (artistId) await p.open('artist', artistId); return;
    }
    if (action.type === 'save-collection') { await p.saveCollection(target); return; }
    if (action.type === 'subscribe' && target.kind === 'artist' && target.detail) { await p.subscribe(target.detail); return; }
    if (target.kind === 'playlist' && target.detail) {
      if (action.type === 'edit-playlist') { p.editPlaylist(target.detail); return; }
      if (action.type === 'delete-playlist') { p.deletePlaylist(target.detail); return; }
      if (action.type === 'sort-playlist') { await p.sortPlaylist(id, action.sort); return; }
    }
    if (action.type === 'move-up' || action.type === 'move-down') { (action.type === 'move-up' ? origin.move?.up : origin.move?.down)?.(); return; }
    if (target.kind === 'song') {
      if (target.queueRecommendationId && ['play', 'enqueue-next', 'enqueue-end', 'remove-queue'].includes(action.type)) {
        if (!valid() || !p.recommendationAction || target.queueRecommendationGeneration === undefined || target.queueRecommendationSession === undefined) return;
        const placement = action.type === 'play' ? 'now' : action.type === 'enqueue-next' ? 'next'
          : action.type === 'enqueue-end' ? 'end' : 'remove';
        await p.recommendationAction(target.queueRecommendationId, placement, target.queueRecommendationGeneration, target.queueRecommendationSession);
        return;
      }
      if (action.type === 'dislike') { if (valid() && p.dislike) await p.dislike(target.song); return; }
      if (action.type === 'like') { await p.like(target.song); return; }
      if (action.type === 'save-song') { await p.saveSong(target.song); return; }
      if (action.type === 'add-to-playlist') { await p.addPlaylist(action.playlistId, target.song); return; }
      if (action.type === 'new-playlist') { p.newPlaylist(target.song); return; }
      if (action.type === 'remove-playlist' && origin.playlistId) { await p.removePlaylistSong(origin.playlistId, target.song); return; }
      if (action.type === 'remove-queue' && target.entryId) { await p.removeQueue(target.entryId); return; }
    }
    if(action.type==='radio' && target.kind!=='song' && p.sourceRadio) {
      let endpoint=id.replace(/^VL/,'');
      let title=target.card.title;
      if(target.kind==='album') {
        const album=target.detail??await p.rpc<AlbumDetailDto>('get_album',{browseId:id});
        if(!valid())return; endpoint=(album.playlistId??album.browseId).replace(/^VL/,'');title=album.title;
      } else if(target.kind==='artist') {
        const artist=target.detail??await p.rpc<ArtistDetailDto>('get_artist',{browseId:id});
        if(!valid())return;endpoint=artist.radioPlaylistId??`RDAMVM${id}`;title=artist.name;
      }
      if(!endpoint.startsWith('RD'))endpoint=`RDAMPL${endpoint}`;
      const page=await p.rpc<SongDto[] | SearchNextDto>('get_artist_radio',{playlistId:endpoint});
      const songs=Array.isArray(page)?page:page.items;
      const continuation=Array.isArray(page)?null:page.continuation;
      const radioId=(!Array.isArray(page)&&page.automixPlaylistId)||endpoint;
      if(valid()){if(!songs.length)throw new Error('No hay canciones disponibles para esta radio.');await p.sourceRadio(songs,{kind:target.kind,id,title},radioId,continuation);}return;
    }
    if(action.type==='play' && target.kind==='playlist' && !id.replace(/^VL/,'').startsWith('RD') && p.playPlaylist) {
      const playlist=target.detail??await p.rpc<PlaylistDetailDto>('get_playlist',{playlistId:id});
      if(valid())await p.playPlaylist(playlist,valid);return;
    }
    let tracks: SongDto[] = [];
    let title = target.kind === 'song' ? target.song.title : target.card.title;
    let artwork = target.kind === 'song' ? target.song.thumbnail : target.card.thumbnail;
    if (target.kind === 'song') tracks = [target.song];
    if (target.kind === 'album') {
      const album = target.detail ?? await p.rpc<AlbumDetailDto>('get_album', { browseId: id });
      if (!valid()) return;
      tracks = album.items.map(song => ({ ...albumTrackWithCredit(song,album), thumbnail: song.thumbnail || album.thumbnail,
        albumId: song.albumId || album.browseId, album: song.album || album.title }));
      title = album.title; artwork = album.thumbnail;
    }
    if (target.kind === 'playlist') {
      if (id.replace(/^VL/, '').startsWith('RD')) {
        const page = await p.rpc<SongDto[] | SearchNextDto>('get_artist_radio', { playlistId: id.replace(/^VL/, '') });
        tracks = Array.isArray(page) ? page : page.items;
      } else {
        tracks = await p.resolvePlaylist(id, valid, origin);
      }
    }
    if (target.kind === 'artist' && action.type === 'radio') {
      const artist = target.detail ?? await p.rpc<ArtistDetailDto>('get_artist', { browseId: id });
      if (!valid()) return;
      if (!artist.radioPlaylistId) throw new Error('Este artista no ofrece una radio disponible.');
      const page = await p.rpc<SongDto[] | SearchNextDto>('get_artist_radio', { playlistId: artist.radioPlaylistId });
      tracks = Array.isArray(page) ? page : page.items;
    }
    if (!valid()) return;
    if (!tracks.length) throw new Error('No hay canciones disponibles para esta acción.');
    if (action.type === 'radio') { await p.radio(tracks[0]); return; }
    if (action.type === 'enqueue-next' || action.type === 'enqueue-end') { await p.enqueue(tracks, action.type === 'enqueue-next' ? 'next' : 'end'); return; }
    if (action.type === 'play' || action.type === 'shuffle') { await p.play(tracks, { kind: target.kind, id, title }, action.type === 'shuffle', artwork); return; }
    throw new Error('Esta acción no está disponible en este contexto.');
  }
}
