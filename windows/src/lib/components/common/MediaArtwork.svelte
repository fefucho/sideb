<script lang="ts">
  import { t } from '$lib/i18n';
  import MoreIcon from '$lib/components/common/MoreIcon.svelte';
  import MenuIcon from '../menu/MenuIcon.svelte';
  import { getContext, onMount } from 'svelte';
  import { PRESENTATION_CONTEXT, type PresentationService } from './presentation';
  import { cardArtworkCandidates, nextArtworkUrl, rejectArtworkAttempt, type ArtworkFailures } from '$lib/images/artwork';
  interface Props { thumbnail: string | null; title: string; active?: boolean; playing?: boolean; pending?: boolean; song?: boolean; round?: boolean; onPlay?: () => void; onMenu?: (event: MouseEvent) => void }
  let { thumbnail, title, active = false, playing = false, pending = false, song = false, round = false, onPlay, onMenu }: Props = $props();
  let root = $state<HTMLDivElement>(); let visible = $state(false); let awake = $state(false);
  let imageSize = $state(160); let pixelRatio = $state(1); let failures = $state<ArtworkFailures>({key:'',urls:[]});
  const presentation = getContext<PresentationService | undefined>(PRESENTATION_CONTEXT);
  const foreground = $derived(presentation?.active(root) ?? true);
  const candidates = $derived(cardArtworkCandidates(thumbnail, imageSize, pixelRatio));
  const requestKey = $derived(JSON.stringify(candidates));
  const selectedUrl = $derived(nextArtworkUrl(candidates, failures.key === requestKey ? failures.urls : []));
  $effect(() => { if(failures.key !== requestKey)failures={key:requestKey,urls:[]}; });
  function reject(key: string, url: string) { failures = rejectArtworkAttempt(failures, requestKey, candidates, key, url); }
  function measure() { if (!foreground || !root) return; const width = root.getBoundingClientRect().width; if(width>0)imageSize=Math.ceil(width/32)*32; pixelRatio=window.devicePixelRatio || 1; }
  $effect(() => { if(foreground)measure(); });
  let mounted = $state(false);
  onMount(() => { mounted = true; });
  $effect(() => {
    if (!mounted || !foreground) return;
    const resize = new ResizeObserver(measure); if(root)resize.observe(root); measure();
    return () => resize.disconnect();
  });
  // Only the playing cover has bars to stop while it is out of view: the others watch nothing.
  $effect(() => {
    if (!mounted || !foreground || !active) { awake = false; visible = false; return; }
    const sync = () => awake = !document.hidden && document.hasFocus(); sync();
    const observer = new IntersectionObserver(([entry]) => { if (foreground) visible = entry.isIntersecting; });
    if (root) observer.observe(root); document.addEventListener('visibilitychange', sync); window.addEventListener('focus', sync); window.addEventListener('blur', sync);
    return () => { observer.disconnect(); document.removeEventListener('visibilitychange', sync); window.removeEventListener('focus', sync); window.removeEventListener('blur', sync); };
  });
</script>
{#snippet imageAttempt(key: string, url: string)}<img src={url} alt="" loading="lazy" decoding="async" onerror={event => { if (event.currentTarget.parentElement === root) reject(key, event.currentTarget.getAttribute('src') ?? url); }} />{/snippet}
<div class="artwork" class:round class:song class:active class:pending bind:this={root}>
  {#if selectedUrl}{#key `${requestKey}\u0000${selectedUrl}`}{@render imageAttempt(requestKey, selectedUrl)}{/key}{:else}<span class="fallback" aria-hidden="true">{#if round}<MenuIcon name="person" />{:else}♫{/if}</span>{/if}
  {#if active}<span class="bars" class:moving={playing && visible && awake && foreground} class:paused={!playing} aria-label={playing ? $t('windows.ui.playingFromThisSource') : $t('windows.ui.sourcePaused')}>{#each [0,1,2,3,4] as bar}<i style={`--bar:${bar}`} ></i>{/each}</span>{/if}
  {#if onPlay}<button type="button" class="play" disabled={pending} aria-label={pending ? $t('home.loading_named', [title]) : active && playing ? $t('home.pause_named', [title]) : $t('home.play_named', [title])} onclick={onPlay}>
    {#if pending}<span class="spinner" aria-hidden="true"></span>{:else if active && playing}<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M7 5h4v14H7zm6 0h4v14h-4z"/></svg>{:else}<svg viewBox="0 0 24 24" aria-hidden="true"><path d="m8 5 11 7-11 7z"/></svg>{/if}
  </button>{/if}
  {#if onMenu}<button type="button" class="menu" aria-label={$t('common.moreOptionsFor', [title])} onclick={onMenu}><MoreIcon /></button>{/if}
</div>
<style>
  .artwork { position:relative; width:100%; height:100%; aspect-ratio:1; border-radius:10px; overflow:hidden; background:var(--sideb-surface-hover); }
  /* Round covers do not clip, or their corner controls would be cut by the circle. */
  .round { border-radius:50%; overflow:visible; } .round img { border-radius:50%; } img { width:100%; height:100%; object-fit:cover; } .fallback { display:grid; height:100%; place-items:center; font-size:30px; color:#aaa; } .fallback :global(svg) { width:34%; height:34%; }
  /* One pattern for every cover (GEN-08): ▶ bottom right, … top right, same size and an opaque enough disc to read over
     any artwork. Small song rows only show ▶, centred. */
  button { position:absolute; display:grid; place-items:center; box-sizing:border-box; padding:0; border:1px solid rgb(255 255 255 / 14%); color:white; background:rgb(22 22 26 / 82%); cursor:pointer; opacity:0; pointer-events:none; transition:opacity .15s, background-color .15s; }
  .play, .menu { right:8px; width:34px; height:34px; border-radius:50%; } .play { bottom:8px; } .menu { top:8px; }
  .song .play { top:50%; left:50%; right:auto; bottom:auto; transform:translate(-50%,-50%); }
  :global(.media-card:hover) button, :global(.media-card:focus-within) button, .artwork:focus-within button, .pending .play { opacity:1; pointer-events:auto; }
  .artwork:not(.song) .play:hover { background:var(--sideb-accent); } .menu:hover { background:rgb(52 52 58 / 94%); } svg { width:18px; height:18px; fill:currentColor; }
  button:focus-visible { opacity:1; outline:2px solid white; outline-offset:-3px; } button:disabled { cursor:wait; }
  .bars { position:absolute; inset:0; display:flex; justify-content:center; align-items:center; gap:3px; background:#0005; pointer-events:none; }
  .bars i { width:3px; height:calc(12px + var(--bar) * 3px); max-height:40%; border-radius:2px; background:white; transform-origin:center; }
  .moving i { animation:wave calc(1.48s + var(--bar) * .09s) ease-in-out infinite alternate; animation-delay:calc(var(--bar) * -.37s); } .paused { opacity:.4; }
  :global(.media-card:hover) .bars, :global(.media-card:focus-within) .bars { opacity:0; }
  .spinner { width:14px; height:14px; border:2px solid #fff5; border-top-color:white; border-radius:50%; animation:spin .8s linear infinite; }
  @keyframes wave { from { transform:scaleY(.35); } to { transform:scaleY(1); } } @keyframes spin { to { transform:rotate(360deg); } }
  @media (prefers-reduced-motion:reduce) { .moving i,.spinner { animation:none; } button { transition:none; } }
</style>
