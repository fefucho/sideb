import { message, type AppMessage } from '../i18n/format';
import type { SongDto } from '../types';

export interface PlaylistDetails { name: string; description: string; privacy: string }
export const PLAYLIST_NAME_LIMIT = 150;
export const PLAYLIST_DESCRIPTION_LIMIT = 5000;
const bytes = (value: string) => new TextEncoder().encode(value).length;

/** Same limits as the commands, which count bytes: an accented name can be too long before 150 characters. */
export function playlistProblem(details: PlaylistDetails): AppMessage | null {
  const name = details.name.trim();
  if (!name || name.length > PLAYLIST_NAME_LIMIT) return message('windows.ui.theNameMustContainBetween1And150Characters');
  if (/[<>]/.test(name)) return message('windows.creator.invalidCharacters');
  if (bytes(name) > PLAYLIST_NAME_LIMIT) return message('windows.creator.tooLong');
  if (bytes(details.description.trim()) > PLAYLIST_DESCRIPTION_LIMIT) return message('windows.ui.theDescriptionCannotExceed5000Characters');
  if (!['PRIVATE', 'UNLISTED', 'PUBLIC'].includes(details.privacy)) return message('windows.ui.chooseAValidPrivacyOption');
  return null;
}

const seconds = (value: string | null | undefined) => value && /^\d+(?::\d{1,2}){1,2}$/.test(value) ? value.split(':').reduce((sum, part) => sum * 60 + Number(part), 0) : 0;
/** "1 h 12 min", "8 min"; null when no song brings its duration. */
export function totalDuration(songs: Pick<SongDto, 'duration'>[]): string | null {
  const total = songs.reduce((sum, song) => sum + seconds(song.duration), 0);
  if (!total) return null;
  const minutes = Math.max(1, Math.round(total / 60)), hours = Math.floor(minutes / 60);
  return [hours ? `${hours} h` : '', minutes % 60 ? `${minutes % 60} min` : ''].filter(Boolean).join(' ');
}
/** Four different covers make a mosaic, as the provider does; with fewer, the first one fills the square. */
export function draftCovers(songs: Pick<SongDto, 'thumbnail'>[]): string[] {
  const covers = [...new Set(songs.flatMap(song => song.thumbnail ? [song.thumbnail] : []))];
  return covers.length >= 4 ? covers.slice(0, 4) : covers.slice(0, 1);
}
/** A stable colour for each name while there are no covers. */
export function draftGradient(name: string): string {
  const value = name.trim().toLowerCase();
  let hash = 0;
  for (const char of value) hash = (hash * 31 + char.codePointAt(0)!) >>> 0;
  const hue = value ? hash % 360 : 356;
  return `linear-gradient(145deg, hsl(${hue} 46% 46%), hsl(${(hue + 38) % 360} 48% 20%))`;
}
export function uniqueSongs(songs: SongDto[], limit = 30): SongDto[] {
  const seen = new Set<string>();
  return songs.filter(song => song.videoId && !song.isUpload && !seen.has(song.videoId) && Boolean(seen.add(song.videoId))).slice(0, limit);
}
