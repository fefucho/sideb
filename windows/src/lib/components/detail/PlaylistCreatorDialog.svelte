<script lang="ts">
  import { untrack } from 'svelte';
  import { t, count, language, resolveMessage, type AppMessage } from '$lib/i18n';
  import { draftCovers, draftGradient, playlistProblem, totalDuration, uniqueSongs, type PlaylistDetails } from '$lib/detail/playlistDraft';
  import { overlayScrollbar } from '$lib/scroll/overlayScrollbar';
  import type { SongDto } from '$lib/types';
  import ControlButton from '../common/ControlButton.svelte';
  import DialogFrame from '../common/DialogFrame.svelte';
  import PlaylistFields from './PlaylistFields.svelte';

  type Source = { id: 'playing' | 'recent' | 'liked'; songs: SongDto[] };
  interface Props {
    /** «Agregar a playlist › Nueva»: the song starts chosen. */
    song?: SongDto | null;
    sources: Source[];
    onSearch: (query: string) => Promise<SongDto[]>;
    /** Creates it, or reuses the one already created on a retry, and resolves with the songs that could not be added. */
    onCreate: (details: PlaylistDetails, songs: SongDto[], onProgress: (done: number) => void) => Promise<SongDto[]>;
    onDone: () => void;
    onClose: () => void;
  }
  let { song = null, sources, onSearch, onCreate, onDone, onClose }: Props = $props();
  let name = $state(''), description = $state(''), privacy = $state('PRIVATE');
  let chosen = $state.raw<SongDto[]>(untrack(() => song ? [song] : []));
  let pending = $state(false), progress = $state(0);
  let error = $state<AppMessage | string | null>(null);
  /** The playlist exists and these songs are still out of it. */
  let missing = $state.raw<SongDto[] | null>(null);
  let query = $state(''), found = $state.raw<SongDto[]>([]), searching = $state(false), searchError = $state(false);
  let picked = $state<Source['id'] | null>(null);
  /** Covers that did not load: neither a broken icon nor a hole in the mosaic. */
  let broken = $state.raw<ReadonlySet<string>>(new Set());
  function discard(url: string) { broken = new Set(broken).add(url); }
  const form = $props.id();
  const labels = { playing: 'windows.creator.playing', recent: 'windows.creator.recent', liked: 'windows.creator.liked' };
  const available = $derived(sources.filter(source => source.songs.length));
  const source = $derived(available.find(item => item.id === picked) ?? available[0]);
  const needle = $derived(query.trim());
  const offered = $derived(needle ? found : uniqueSongs(source?.songs ?? []));
  const chosenIds = $derived(new Set(chosen.map(item => item.videoId)));
  const covers = $derived(draftCovers(chosen.filter(item => !broken.has(item.thumbnail ?? ''))));
  const facts = $derived([chosen.length ? count('common.songCount', chosen.length, $language) : $t('windows.creator.noSongs'), totalDuration(chosen)].filter(Boolean).join(' · '));

  $effect(() => {
    const value = needle;
    searchError = false;
    if (!value) { found = []; searching = false; return; }
    searching = true;
    let current = true;
    const timer = setTimeout(() => void onSearch(value).then(songs => { if (current) found = uniqueSongs(songs); })
      .catch(() => { if (current) { found = []; searchError = true; } }).finally(() => { if (current) searching = false; }), 320);
    return () => { current = false; clearTimeout(timer); };
  });
  function toggle(item: SongDto) { chosen = chosenIds.has(item.videoId) ? chosen.filter(other => other.videoId !== item.videoId) : [...chosen, item]; }
  async function run(songs: SongDto[]) {
    const details = { name: name.trim(), description: description.trim(), privacy };
    if (pending) return;
    error = playlistProblem(details);
    if (error) return;
    pending = true; progress = 0;
    try {
      const failed = await onCreate(details, songs, done => progress = done);
      if (failed.length) missing = failed; else onDone();
    } catch (cause) { error = cause && typeof cause === 'object' && 'message' in cause ? String(cause.message) : String(cause); }
    finally { pending = false; }
  }
  /** Escape or a stray click outside must not throw away what was already put together; Cancelar always does. */
  function leave() { if (!name.trim() && !description.trim() && chosen.length === (song ? 1 : 0)) onClose(); }
  function submit(event: SubmitEvent) { event.preventDefault(); void run(chosen); }
  function searchKey(event: KeyboardEvent) {
    // Enter searches nothing new and must not create the playlist by surprise.
    if (event.key === 'Enter') event.preventDefault();
    if (event.key === 'Escape' && query) { event.preventDefault(); event.stopPropagation(); query = ''; }
  }
</script>

{#snippet row(item: SongDto)}
  <span class="thumb">{#if item.thumbnail && !broken.has(item.thumbnail)}<img src={item.thumbnail} alt="" loading="lazy" onerror={() => discard(item.thumbnail!)} />{:else}♫{/if}</span>
  <span class="names"><b>{item.title}</b><small>{item.artists}</small></span>
{/snippet}
{#snippet cross()}<svg viewBox="0 0 16 16" aria-hidden="true"><path d="m4.5 4.5 7 7m0-7-7 7" /></svg>{/snippet}

{#if missing}
  <DialogFrame title={$t('windows.creator.partialTitle')} width={480} busy={pending} onClose={onDone}>
    <p class="note">{$t('windows.creator.partialBody', [name.trim()])}</p>
    <ul class="songs missing">{#each missing as item (item.videoId)}<li>{@render row(item)}</li>{/each}</ul>
    {#if error}<p class="error" role="alert">{resolveMessage(error, $language)}</p>{/if}
    {#snippet footer()}
      <ControlButton disabled={pending} onclick={onDone}>{$t(song ? 'windows.creator.done' : 'windows.creator.open')}</ControlButton>
      <ControlButton emphasis="prominent" data-autofocus disabled={pending} onclick={() => run(missing!)}>{pending ? $t('windows.creator.adding', [Math.min(progress + 1, missing!.length), missing!.length]) : $t('sidebar.retry')}</ControlButton>
    {/snippet}
  </DialogFrame>
{:else}
  <DialogFrame title={$t('detail.playlistEditor.createTitle')} width={880} busy={pending} onClose={leave}>
    <form id={form} class="creator" onsubmit={submit}>
      <section class="preview" aria-label={name.trim() || $t('detail.playlistEditor.createTitle')}>
        <div class="summary">
          <div class="cover" class:mosaic={covers.length === 4} style:background={covers.length ? undefined : draftGradient(name)}>
            {#each covers as cover (cover)}<img src={cover} alt="" onerror={() => discard(cover)} />{:else}<span aria-hidden="true">{[...name.trim()][0]?.toUpperCase() ?? '♫'}</span>{/each}
          </div>
          <div class="identity"><h3 class:blank={!name.trim()}>{name.trim() || $t('detail.playlistEditor.createTitle')}</h3><p aria-live="polite">{facts}</p></div>
        </div>
        {#if chosen.length}
          <ul class="songs chosen" use:overlayScrollbar>{#each chosen as item (item.videoId)}
            <li>{@render row(item)}<button type="button" class="round" disabled={pending} aria-label={$t('windows.creator.removeSong', [item.title])} title={$t('windows.creator.removeSong', [item.title])} onclick={() => toggle(item)}>{@render cross()}</button></li>
          {/each}</ul>
        {:else}<p class="empty">{$t('windows.creator.empty')}</p>{/if}
      </section>
      <div class="editor" use:overlayScrollbar>
        <PlaylistFields bind:name bind:description bind:privacy disabled={pending} />
        <section class="add" aria-labelledby={`${form}-add`}>
          <h3 id={`${form}-add`}>{$t('windows.creator.add')}</h3>
          <div class="search"><svg viewBox="0 0 16 16" aria-hidden="true"><circle cx="7" cy="7" r="4.3" /><path d="m10.3 10.3 3.2 3.2" /></svg>
            <input type="text" bind:value={query} spellcheck="false" autocomplete="off" disabled={pending} placeholder={$t('windows.creator.search')} aria-label={$t('windows.creator.search')} onkeydown={searchKey} />
            {#if query}<button type="button" class="round" aria-label={$t('detail.search.clear')} onclick={() => query = ''}>{@render cross()}</button>{/if}</div>
          {#if !needle && available.length > 1}<div class="sources">{#each available as item (item.id)}<button type="button" aria-pressed={item.id === source?.id} onclick={() => picked = item.id}>{$t(labels[item.id])}</button>{/each}</div>{/if}
          <div class="results" aria-busy={searching} use:overlayScrollbar>
            {#if searching && !found.length}<p class="empty" role="status">{$t('windows.ui.loadingSongs')}</p>
            {:else if searchError}<p class="empty" role="alert">{$t('windows.creator.searchFailed')}</p>
            {:else if !offered.length}<p class="empty">{needle ? $t('windows.creator.noResults', [needle]) : $t('windows.creator.noSuggestions')}</p>
            {:else}<ul class="songs">{#each offered as item (item.videoId)}{@const added = chosenIds.has(item.videoId)}
              <li><button type="button" class="pick" class:added disabled={pending} aria-pressed={added} aria-label={$t(added ? 'windows.creator.removeSong' : 'windows.creator.addSong', [item.title])} onclick={() => toggle(item)}>{@render row(item)}<span class="time">{item.duration ?? ''}</span><span class="mark"><svg viewBox="0 0 16 16" aria-hidden="true">{#if added}<path d="m3.5 8.5 3 3 6-7" />{:else}<path d="M8 3.5v9M3.5 8h9" />{/if}</svg></span></button></li>
            {/each}</ul>{/if}
          </div>
        </section>
      </div>
    </form>
    {#if error}<p class="error" role="alert">{resolveMessage(error, $language)}</p>{/if}
    {#snippet footer()}
      <ControlButton disabled={pending} onclick={onClose}>{$t('update.cancel')}</ControlButton>
      <ControlButton emphasis="prominent" type="submit" {form} disabled={pending || !name.trim()}>{!pending ? $t('windows.creator.create') : progress > 0 && chosen.length ? $t('windows.creator.adding', [Math.min(progress + 1, chosen.length), chosen.length]) : $t('windows.ui.creating')}</ControlButton>
    {/snippet}
  </DialogFrame>
{/if}

<style>
  .creator { display:grid; grid-template-columns:264px minmax(0,1fr); gap:24px; height:min(580px, calc(100dvh - 204px)); min-height:280px; }
  .preview { display:flex; flex-direction:column; gap:14px; min-height:0; box-sizing:border-box; padding:16px; border-radius:14px; background:rgb(255 255 255 / 4%); }
  .summary { display:flex; flex:none; flex-direction:column; gap:12px; }
  .cover { display:grid; place-items:center; width:100%; aspect-ratio:1; overflow:hidden; border-radius:10px; background:#303036; box-shadow:0 10px 24px rgb(0 0 0 / 35%); }
  .cover.mosaic { grid-template:1fr 1fr / 1fr 1fr; } .cover img { width:100%; height:100%; min-height:0; object-fit:cover; }
  .cover span { color:rgb(255 255 255 / 88%); font-size:76px; line-height:1; font-weight:700; }
  .identity { min-width:0; } h3 { margin:0; font-size:15px; line-height:20px; font-weight:700; }
  .identity h3 { overflow:hidden; font-size:18px; line-height:23px; display:-webkit-box; -webkit-box-orient:vertical; -webkit-line-clamp:2; line-clamp:2; overflow-wrap:anywhere; } .identity h3.blank { color:#94949d; }
  .identity p { margin:3px 0 0; color:#b0b0b9; font-size:13px; line-height:18px; }
  .songs { margin:0; padding:0; list-style:none; } .songs li { display:flex; align-items:center; gap:10px; min-width:0; content-visibility:auto; contain-intrinsic-size:auto 46px; }
  .chosen { flex:1; min-height:0; margin-inline:-6px; overflow:auto; } .chosen li { height:46px; padding-inline:6px; border-radius:8px; } .chosen li:hover { background:rgb(255 255 255 / 6%); }
  .thumb { display:grid; flex:none; place-items:center; width:38px; height:38px; overflow:hidden; border-radius:var(--sideb-track-artwork-radius, 4px); color:#aaa; background:#34343a; } .thumb img { width:100%; height:100%; object-fit:cover; }
  .names { flex:1; min-width:0; } .names b, .names small { display:block; overflow:hidden; text-overflow:ellipsis; white-space:nowrap; }
  .names b { color:#f1f1f4; font-size:13.5px; line-height:18px; font-weight:500; } .names small { color:#a9a9b2; font-size:12px; line-height:16px; }
  svg { width:16px; height:16px; fill:none; stroke:currentColor; stroke-width:1.5; stroke-linecap:round; stroke-linejoin:round; }
  .round { display:grid; flex:none; place-items:center; width:28px; height:28px; padding:0; border:0; border-radius:50%; color:#b0b0b9; background:none; cursor:pointer; } .round:hover { color:#fff; background:rgb(255 255 255 / 12%); } .round svg { width:14px; height:14px; }
  .empty { margin:0; padding:10px 2px; color:#a3a3ac; font-size:13px; line-height:18px; }
  .editor { display:flex; flex-direction:column; gap:16px; min-width:0; min-height:0; margin:-3px; padding:3px; overflow:auto; }
  .add { display:flex; flex:1 0 230px; flex-direction:column; gap:10px; min-height:230px; }
  .search { display:flex; flex:none; align-items:center; gap:9px; box-sizing:border-box; height:40px; padding:0 6px 0 13px; border:1px solid rgb(255 255 255 / 14%); border-radius:20px; background:#1b1b1f; }
  .search > svg { flex:none; color:#b0b0b9; } .search:focus-within { border-color:var(--sideb-highlight); box-shadow:0 0 0 1px var(--sideb-highlight); }
  .search input { flex:1; min-width:0; height:100%; padding:0; border:0; outline:0; color:#f7f7f8; background:none; font:inherit; font-size:14px; } .search input::placeholder { color:#8b8b94; opacity:1; }
  .sources { display:flex; flex:none; flex-wrap:wrap; gap:6px; }
  .sources button { height:28px; padding:0 12px; border:0; border-radius:14px; color:#c3c3cb; background:rgb(255 255 255 / 7%); font:inherit; font-size:12.5px; font-weight:600; cursor:pointer; }
  .sources button:hover { color:#fff; background:rgb(255 255 255 / 12%); } .sources button[aria-pressed=true] { color:#fff; background:color-mix(in srgb,var(--sideb-accent) 60%,transparent); }
  .results { flex:1; min-height:0; margin-inline:-6px; overflow:auto; } .results .empty { padding-inline:8px; }
  .pick { display:flex; align-items:center; gap:10px; width:100%; height:48px; min-width:0; padding:0 6px; border:0; border-radius:8px; color:inherit; background:none; font:inherit; text-align:start; cursor:pointer; } .pick:hover { background:rgb(255 255 255 / 7%); }
  .time { flex:none; color:#a3a3ac; font-size:12.5px; font-variant-numeric:tabular-nums; }
  .mark { display:grid; flex:none; place-items:center; box-sizing:border-box; width:28px; height:28px; border:1px solid rgb(255 255 255 / 20%); border-radius:50%; color:#e2e2e7; } .pick:hover .mark { background:rgb(255 255 255 / 10%); }
  .added .mark, .added:hover .mark { border-color:transparent; color:#fff; background:var(--sideb-accent); } .mark svg { width:14px; height:14px; stroke-width:1.7; }
  button:focus-visible { outline:2px solid var(--sideb-highlight); outline-offset:-2px; } .sources button:focus-visible { outline-offset:2px; }
  button:disabled { cursor:default; opacity:.6; }
  .note { margin:0 0 12px; color:#c3c3cb; font-size:14px; line-height:1.5; } .missing li { height:48px; } .error { margin:12px 0 0; color:#ffb4b9; font-size:13px; }
  /* Short windows: the cover steps aside so the chosen songs keep their place. */
  @media (max-height:760px) { .summary { flex-direction:row; align-items:center; } .cover { flex:none; width:84px; } .cover span { font-size:38px; } .identity h3 { font-size:16px; line-height:20px; }
    .editor { gap:12px; } .add { gap:8px; flex-basis:210px; min-height:210px; } }
</style>
