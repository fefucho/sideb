<script lang="ts">
  import { t } from '$lib/i18n';
  import type { Snippet } from 'svelte';
  import ExplicitBadge from '../common/ExplicitBadge.svelte';
  import ClampedText from './ClampedText.svelte';
  import { contentRating, type ContentMetadata } from '$lib/contentRating';
  let { identity, title, thumbnail, kind, credit, summary, description, onDescription, actions, tools, content }:
    { identity:string;title:string;thumbnail:string|null;kind:string;credit?:Snippet;summary?:string|null;description?:string|null;onDescription?:()=>void;actions:Snippet;tools?:Snippet;content?:ContentMetadata } = $props();
  let failed = $state(false);
  $effect(()=>{identity;thumbnail;failed=false;});
</script>
<!-- The actions live beside the cover, closing on its bottom edge, at every width: nothing ever drops to a row below (PLA-01). -->
<header class="collection-header">
  <div class="identity">
    {#if thumbnail&&!failed}<img class="artwork" src={thumbnail} alt={$t('windows.fullscreen.artwork', [title])} onerror={()=>failed=true} />{:else}<div class="artwork placeholder" aria-hidden="true">♫</div>{/if}
    <div class="metadata">
      <div class="eyebrow">{kind}</div>
      <h1 {title}>{title}</h1>
      {#if credit || contentRating(content) !== 'unknown'}<div class="credit">{#if content}<ExplicitBadge item={content} />{/if}{#if credit}{@render credit()}{/if}</div>{/if}
      {#if summary}<p class="summary" role="status">{summary}</p>{/if}
      {#if description}<ClampedText text={description} label={$t('windows.ui.readFullDescription')} onOpen={onDescription} />{/if}
      <div class="toolbar"><div class="actions">{@render actions()}</div>{#if tools}<div class="tools">{@render tools()}</div>{/if}</div>
    </div>
  </div>
</header>
<style>
  .collection-header { container:collection-header / inline-size; padding:28px var(--page-gutter) 20px; color:#f7f7f8; }
  /* Cover, gap and title shrink with the page instead of jumping between fixed sizes. */
  .identity { --cover:clamp(124px,24cqi,216px); display:flex; align-items:flex-end; gap:clamp(18px,3.2cqi,28px); min-width:0; }
  .artwork { flex:none; width:var(--cover); height:var(--cover); border-radius:10px; object-fit:cover; background:#303036; box-shadow:0 16px 28px #0006; }
  .placeholder { display:grid; place-items:center; color:#ddd; font-size:56px; }
  .metadata { container:collection-column / inline-size; display:flex; flex:1; flex-direction:column; align-items:flex-start; gap:6px; min-width:0; min-height:var(--cover); }
  .eyebrow { color:#aaaab1; font-size:12px; line-height:16px; font-weight:700; letter-spacing:.12em; text-transform:uppercase; }
  h1 { flex:none; max-width:100%; margin:0; font-size:clamp(24px,7cqi,40px); line-height:1.14; letter-spacing:-.4px; overflow-wrap:anywhere; display:-webkit-box; -webkit-box-orient:vertical; -webkit-line-clamp:2; line-clamp:2; overflow:hidden; }
  .credit { display:flex; align-items:center; gap:6px; min-width:0; max-width:100%; font-size:clamp(15px,3.2cqi,18px); line-height:1.35; font-weight:600; }
  .credit > :global(:last-child) { min-width:0; overflow:hidden; text-overflow:ellipsis; white-space:nowrap; }
  .summary { max-width:100%; margin:0; color:#b6b6be; font-size:14px; line-height:19px; overflow-wrap:anywhere; }
  .toolbar { position:relative; display:flex; align-items:center; justify-content:space-between; gap:16px; box-sizing:border-box; width:100%; min-width:0; margin-top:auto; padding-top:10px; }
  .actions { display:flex; flex:none; align-items:center; gap:8px; }
  .tools { display:flex; flex:1; justify-content:flex-end; min-width:0; }
  /* What gives way, in this order: the search field, then the words of Aleatorio, then those of Reproducir. */
  @container collection-column (min-width:264px) and (max-width:559px) { .tools { flex:none; }
    .toolbar:has(:global([data-search-open])) .tools { position:absolute; inset-inline:140px 0; bottom:0; }
    .toolbar:has(:global([data-search-open])) .actions > :global(:not(:first-child)) { visibility:hidden; } }
  @container collection-column (max-width:441px) { .actions { --control-action-padding:14px; } .actions > :global(.collapsible-late) { width:40px; padding:0; } .actions > :global(.collapsible-late .label) { display:none; } }
  @container collection-column (max-width:371px) { .toolbar { gap:8px; } .actions > :global(.collapsible-last) { width:40px; padding:0; } .actions > :global(.collapsible-last .label) { display:none; }
    .toolbar:has(:global([data-search-open])) .tools { inset-inline-start:48px; } }
  @container collection-column (max-width:290px) { .actions { gap:4px; } .toolbar { gap:4px; } }
  /* Smallest window with both side columns open: two lines, still beside the cover, and the search field is whole again (FIX-431). */
  @container collection-column (max-width:263px) { .toolbar { flex-wrap:wrap; gap:8px; } .tools { flex:1 0 100%; } }
  @container collection-header (max-width:360px) { .identity { --cover:100px; align-items:flex-start; gap:14px; } h1 { font-size:22px; } }
</style>
