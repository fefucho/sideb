//! Random access inside a playlist.
//!
//! YouTube pages a playlist 100 rows at a time and each page only names the next one, so a
//! 3,000-song list costs 32 requests one after the other. The token itself is not opaque though: it
//! carries the row to start from, and rewriting that number returns that page directly (checked
//! 2026-12-28 against a public 3,219-song list: 32 pages in 5.5 s six at a time instead of 24.6 s,
//! same songs in the same order).
//!
//! The number counts *raw* positions, including the songs YouTube leaves out of the page because
//! they are unavailable. A page therefore starts exactly where it was asked to, always brings about
//! 100 playable rows, and may reach into the next one. Everything here is best effort: anything that
//! does not look as expected returns `None` and the caller goes back to paging in order.

use base64::{
    alphabet,
    engine::{DecodePaddingMode, GeneralPurpose, GeneralPurposeConfig},
    Engine as _,
};

use crate::{PlaylistContinuation, SongItem};

/// `browseContinuation` wrapper → its payload, both as protobuf field numbers.
const WRAPPER: u64 = 80_226_972;
const PAYLOAD: u64 = 3;
/// `PT:<base64 { 1: raw row }>` inside the payload.
const POSITION: u64 = 15;
const POSITION_PREFIX: &str = "PT:";

/// Rows YouTube puts in a page.
pub const PAGE_ROWS: u32 = 100;

const URL_SAFE: GeneralPurpose = GeneralPurpose::new(
    &alphabet::URL_SAFE,
    GeneralPurposeConfig::new().with_decode_padding_mode(DecodePaddingMode::Indifferent),
);

/// The raw row a playlist token starts from.
pub fn token_row(token: &str) -> Option<u32> {
    let wrapper = decode(token)?;
    let envelope = bytes_field(&fields(&wrapper)?, WRAPPER)?.to_vec();
    let payload = decode(std::str::from_utf8(bytes_field(&fields(&envelope)?, PAYLOAD)?).ok()?)?;
    let payload = fields(&payload)?;
    let position = std::str::from_utf8(bytes_field(&payload, POSITION)?).ok()?;
    let position = decode(position.strip_prefix(POSITION_PREFIX)?)?;
    fields(&position)?.iter().find_map(|field| match field.value {
        Value::Varint(value) if field.number == 1 => u32::try_from(value).ok(),
        _ => None,
    })
}

/// The same token, starting from another raw row. Every other field stays as YouTube sent it.
pub fn token_at(token: &str, row: u32) -> Option<String> {
    token_row(token)?; // only tokens we fully understand are rewritten
    let wrapper = decode(token)?;
    let envelope = bytes_field(&fields(&wrapper)?, WRAPPER)?.to_vec();
    let payload = decode(std::str::from_utf8(bytes_field(&fields(&envelope)?, PAYLOAD)?).ok()?)?;

    let mut position = vec![1 << 3];
    put_varint(&mut position, u64::from(row));
    let position = format!("{POSITION_PREFIX}{}", encode(&position).trim_end_matches('='));
    let payload = replace(&payload, POSITION, position.as_bytes())?;
    let payload = urlencoding::encode(&encode(&payload)).into_owned();
    let envelope = replace(&envelope, PAYLOAD, payload.as_bytes())?;
    let wrapper = replace(&wrapper, WRAPPER, &envelope)?;
    Some(urlencoding::encode(&encode(&wrapper)).into_owned())
}

/// One page and the raw rows it covers: `start..next` (`next` is `None` on the last page).
#[derive(Debug, Clone)]
pub struct PlaylistChunk {
    pub start: u32,
    pub items: Vec<SongItem>,
    /// `playlistSetVideoId` of each item: what tells two copies of the same song apart.
    pub row_ids: Vec<Option<String>>,
    pub next: Option<u32>,
    pub continuation: Option<String>,
}

impl PlaylistChunk {
    pub fn new(start: u32, page: PlaylistContinuation, row_ids: Vec<Option<String>>) -> Self {
        Self {
            start,
            row_ids,
            next: page.continuation.as_deref().and_then(token_row),
            items: page.items,
            continuation: page.continuation,
        }
    }
}

/// Raw rows between two pages that neither of them brought, for a page that came shorter than usual.
pub fn holes(chunks: &[PlaylistChunk]) -> Vec<u32> {
    let mut bounds: Vec<_> = chunks.iter().map(|chunk| (chunk.start, chunk.next)).collect();
    bounds.sort_unstable();
    bounds
        .windows(2)
        .filter_map(|pair| pair[0].1.filter(|next| *next > pair[0].0 && *next < pair[1].0))
        .collect()
}

/// Raw rows to ask for so that `start..total` is covered.
pub fn chunk_starts(start: u32, total: u32) -> Vec<u32> {
    (start..total).step_by(PAGE_ROWS as usize).collect()
}

/// What joining a run of pages gives.
#[derive(Debug, Clone)]
pub struct JoinedPages {
    pub items: Vec<SongItem>,
    /// Still set when the list turned out longer than its header said.
    pub continuation: Option<String>,
}

/// Join pages fetched out of order into the list YouTube would have paged one by one. `None` when
/// they do not line up — a hole, a page that ends early, an overlap that cannot be told apart — so
/// the caller pages in order rather than return a queue with a song missing or twice.
pub fn join(mut chunks: Vec<PlaylistChunk>) -> Option<JoinedPages> {
    chunks.sort_by_key(|chunk| chunk.start);
    let mut chunks = chunks.into_iter();
    let mut joined = chunks.next()?;
    for chunk in chunks {
        let Some(covered) = joined.next else {
            // The list ended before this page: only an empty one is consistent with that.
            if chunk.items.is_empty() {
                continue;
            }
            return None;
        };
        if covered < chunk.start {
            return None;
        }
        if chunk.next.is_some_and(|next| next < covered) {
            // Nothing in it that the previous pages did not already bring.
            continue;
        }
        let repeated = overlap(&joined, &chunk, (covered - chunk.start) as usize)?;
        joined.items.extend(chunk.items.into_iter().skip(repeated));
        joined.row_ids.extend(chunk.row_ids.into_iter().skip(repeated));
        joined.next = chunk.next;
        joined.continuation = chunk.continuation;
    }
    Some(JoinedPages { items: joined.items, continuation: joined.continuation })
}

/// How many rows at the head of `after` are the tail of `before`. `rows` is how many raw rows the two
/// pages share, some of which may be unavailable songs neither of them shows.
fn overlap(before: &PlaylistChunk, after: &PlaylistChunk, rows: usize) -> Option<usize> {
    let limit = rows.min(before.items.len()).min(after.items.len());
    let (tail, head) = (&before.row_ids[before.row_ids.len() - limit..], &after.row_ids[..limit]);
    if tail.iter().chain(head).all(Option::is_some) {
        // Occurrence ids are unique in a list, so this is exact even with repeated songs.
        return (0..=limit).rev().find(|count| tail[limit - count..] == head[..*count]);
    }
    let video = |songs: &[SongItem]| songs.iter().map(|s| s.video_id.clone()).collect::<Vec<_>>();
    let tail = video(&before.items[before.items.len() - limit..]);
    let head = video(&after.items[..limit]);
    let mut matches = (1..=limit).filter(|count| tail[limit - count..] == head[..*count]);
    let first = matches.next();
    if matches.next().is_some() {
        return None; // the same song over and over: impossible to tell which copies are repeated
    }
    Some(first.unwrap_or(0))
}

// --- just enough protobuf ------------------------------------------------------------------------

enum Value<'a> {
    Varint(u64),
    Bytes(&'a [u8]),
    Fixed,
}

struct Field<'a> {
    number: u64,
    value: Value<'a>,
    /// The field exactly as it came, tag included.
    raw: &'a [u8],
}

fn fields(mut input: &[u8]) -> Option<Vec<Field<'_>>> {
    let mut out = Vec::new();
    while !input.is_empty() {
        let whole = input;
        let tag = varint(&mut input)?;
        let value = match tag & 7 {
            0 => Value::Varint(varint(&mut input)?),
            1 => {
                input = input.get(8..)?;
                Value::Fixed
            }
            2 => {
                let length = usize::try_from(varint(&mut input)?).ok()?;
                let bytes = input.get(..length)?;
                input = &input[length..];
                Value::Bytes(bytes)
            }
            5 => {
                input = input.get(4..)?;
                Value::Fixed
            }
            _ => return None,
        };
        out.push(Field { number: tag >> 3, value, raw: &whole[..whole.len() - input.len()] });
    }
    Some(out)
}

fn bytes_field<'a>(fields: &[Field<'a>], number: u64) -> Option<&'a [u8]> {
    fields.iter().find_map(|field| match field.value {
        Value::Bytes(bytes) if field.number == number => Some(bytes),
        _ => None,
    })
}

fn replace(message: &[u8], number: u64, bytes: &[u8]) -> Option<Vec<u8>> {
    let mut out = Vec::with_capacity(message.len() + bytes.len());
    for field in fields(message)? {
        if field.number == number {
            put_varint(&mut out, number << 3 | 2);
            put_varint(&mut out, bytes.len() as u64);
            out.extend_from_slice(bytes);
        } else {
            out.extend_from_slice(field.raw);
        }
    }
    Some(out)
}

fn varint(input: &mut &[u8]) -> Option<u64> {
    let mut value = 0u64;
    for shift in (0..64).step_by(7) {
        let (&byte, rest) = input.split_first()?;
        *input = rest;
        value |= u64::from(byte & 0x7f) << shift;
        if byte & 0x80 == 0 {
            return Some(value);
        }
    }
    None
}

fn put_varint(out: &mut Vec<u8>, mut value: u64) {
    while value >= 0x80 {
        out.push((value as u8 & 0x7f) | 0x80);
        value >>= 7;
    }
    out.push(value as u8);
}

/// YouTube percent-encodes the padding and uses the URL alphabet; accept the standard one as well.
fn decode(text: &str) -> Option<Vec<u8>> {
    let text = urlencoding::decode(text).ok()?;
    URL_SAFE.decode(text.trim_end_matches('=').replace('+', "-").replace('/', "_")).ok()
}

fn encode(bytes: &[u8]) -> String {
    URL_SAFE.encode(bytes)
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Two consecutive tokens of the same public playlist, as YouTube sent them.
    const FIRST: &str = "4qmFsgJdEg9WTFBMTGZrU3pyazB4ZnMaOmVoNVFWRHBEUjJOcFJVUk5NRTFxUmtaUmExcENUMFZXUms5RVZrUk5SRW1TQVFNSXVnVHdBUUElM0SaAg1QTExma1N6cmsweGZz";
    const SECOND: &str = "4qmFsgJbEg9WTFBMTGZrU3pyazB4ZnMaOGVoOVFWRHBEVFhOQ1NXaEJORTlGV1hoTmVsSkVVa1JuTVZKRlRUUlJha2wza2dFRENMb0U4QUVBmgINUExMZmtTenJrMHhmcw%3D%3D";

    fn song(video: &str) -> SongItem {
        SongItem { video_id: video.into(), ..SongItem::default() }
    }

    fn chunk(start: u32, next: Option<u32>, videos: &[&str]) -> PlaylistChunk {
        PlaylistChunk {
            start,
            next,
            items: videos.iter().map(|video| song(video)).collect(),
            row_ids: videos.iter().map(|video| Some(format!("row-{video}"))).collect(),
            continuation: next.map(|row| format!("token-{row}")),
        }
    }

    fn ids(joined: &JoinedPages) -> Vec<&str> {
        joined.items.iter().map(|song| song.video_id.as_str()).collect()
    }

    #[test]
    fn real_tokens_carry_the_raw_row_and_can_be_moved() {
        let (first, second) = (token_row(FIRST).unwrap(), token_row(SECOND).unwrap());
        assert!(first >= 100, "first page covers at least its 100 rows: {first}");
        assert!(second >= first + 100, "{first} → {second}");

        let moved = token_at(FIRST, 2_100).unwrap();
        assert_eq!(token_row(&moved), Some(2_100));
        assert_eq!(token_row(&token_at(&moved, first).unwrap()), Some(first));
        // The playlist and YouTube's own options survive the rewrite untouched.
        let envelope = |token: &str| {
            let wrapper = decode(token).unwrap();
            bytes_field(&fields(&wrapper).unwrap(), WRAPPER).unwrap().to_vec()
        };
        let (before, after) = (envelope(FIRST), envelope(&moved));
        for number in [2, 35] {
            assert_eq!(
                bytes_field(&fields(&before).unwrap(), number),
                bytes_field(&fields(&after).unwrap(), number)
            );
        }
    }

    #[test]
    fn unknown_tokens_are_left_alone() {
        for token in ["", "abc", "4qmF", "no-es-un-token", "4qmFsgJbEg9W%3D%3D", "CGciEEI"] {
            assert_eq!(token_row(token), None, "{token}");
            assert_eq!(token_at(token, 5), None, "{token}");
        }
    }

    #[test]
    fn starts_cover_the_rest_of_the_list() {
        assert_eq!(chunk_starts(103, 350), [103, 203, 303]);
        assert!(chunk_starts(100, 100).is_empty());
        assert!(chunk_starts(120, 100).is_empty());
    }

    #[test]
    fn pages_join_in_order_without_repeating_the_overlap() {
        // Page 0 skipped one unavailable song, so it reaches one row into page 3.
        let joined = join(vec![
            chunk(3, Some(6), &["d", "e", "f"]),
            chunk(6, None, &["g"]),
            chunk(0, Some(4), &["a", "c", "d"]),
        ])
        .unwrap();
        assert_eq!(ids(&joined), ["a", "c", "d", "e", "f", "g"]);
        assert_eq!(joined.continuation, None);
    }

    #[test]
    fn a_longer_list_than_announced_keeps_its_token() {
        let joined = join(vec![chunk(0, Some(2), &["a", "b"]), chunk(2, Some(4), &["c", "d"])]);
        assert_eq!(joined.unwrap().continuation.as_deref(), Some("token-4"));
    }

    #[test]
    fn a_shorter_list_ends_where_youtube_says() {
        let joined = join(vec![chunk(0, None, &["a", "b"]), chunk(2, None, &[])]).unwrap();
        assert_eq!(ids(&joined), ["a", "b"]);
        assert!(join(vec![chunk(0, None, &["a", "b"]), chunk(2, None, &["c"])]).is_none());
    }

    #[test]
    fn holes_are_not_papered_over() {
        let short = vec![chunk(0, Some(2), &["a", "b"]), chunk(3, None, &["d"])];
        assert_eq!(holes(&short), [2]);
        assert!(join(short).is_none());
        assert!(holes(&[chunk(0, Some(3), &["a", "b"]), chunk(2, None, &["c"])]).is_empty());
        assert!(join(Vec::new()).is_none());
    }

    #[test]
    fn repeated_songs_survive_and_ambiguous_overlaps_are_refused() {
        // The same recording several times in a row: different occurrences, all of them stay.
        let page = |start, next, videos: &[&str], rows: &[&str]| PlaylistChunk {
            row_ids: rows.iter().map(|row| Some((*row).to_owned())).collect(),
            ..chunk(start, next, videos)
        };
        let joined = join(vec![
            page(0, Some(4), &["a", "x", "x", "x"], &["1", "2", "3", "4"]),
            page(2, None, &["x", "x", "x", "b"], &["3", "4", "5", "6"]),
        ])
        .unwrap();
        assert_eq!(ids(&joined), ["a", "x", "x", "x", "x", "b"]);

        // Without occurrence ids the song itself has to do, unless it could be read two ways.
        let anonymous = |start, next, videos: &[&str]| PlaylistChunk {
            row_ids: vec![None; videos.len()],
            ..chunk(start, next, videos)
        };
        let joined =
            join(vec![anonymous(0, Some(3), &["a", "b", "c"]), anonymous(2, None, &["c", "d"])]);
        assert_eq!(ids(&joined.unwrap()), ["a", "b", "c", "d"]);
        assert!(join(vec![
            anonymous(0, Some(4), &["a", "x", "x"]),
            anonymous(2, None, &["x", "x", "b"]),
        ])
        .is_none());
    }
}
