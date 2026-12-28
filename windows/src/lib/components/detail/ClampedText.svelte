<script lang="ts">
  import { onMount } from 'svelte';
  import { t } from '$lib/i18n';
  /** Two lines of a description. «más» closes the second line, and only when there is more to read (PLA-09, ART-06). */
  let { text, label, lines = 2, onOpen }: { text: string; label: string; lines?: number; onOpen?: () => void } = $props();
  let content: HTMLSpanElement;
  let cut = $state(false);
  let measure = () => {};
  onMount(() => {
    measure = () => { if (content) cut = content.scrollHeight > content.clientHeight + 2; };
    const observer = new ResizeObserver(() => measure());
    observer.observe(content); measure();
    return () => observer.disconnect();
  });
  $effect(() => { text; lines; measure(); });
</script>
<button class="description" class:cut type="button" aria-label={label} title={cut ? undefined : label} style:--lines={lines} onclick={onOpen}><span class="text" bind:this={content}>{text}</span>{#if cut}<b>{$t('detail.more')}</b>{/if}</button>
<style>
  .description { position:relative; display:block; flex:none; max-width:min(720px,100%); padding:0; border:0; border-radius:4px; color:#b6b6be; background:none; font:inherit; font-size:13px; line-height:18px; text-align:start; cursor:pointer; }
  .text { display:block; max-height:calc(var(--lines) * 18px); overflow:hidden; overflow-wrap:anywhere; }
  .cut .text { -webkit-mask:linear-gradient(#000 0 0) top / 100% calc(100% - 18px) no-repeat, linear-gradient(to right,#000 calc(100% - 84px),transparent calc(100% - 38px)) bottom / 100% 18px no-repeat; mask:linear-gradient(#000 0 0) top / 100% calc(100% - 18px) no-repeat, linear-gradient(to right,#000 calc(100% - 84px),transparent calc(100% - 38px)) bottom / 100% 18px no-repeat; }
  .cut:dir(rtl) .text { -webkit-mask-image:linear-gradient(#000 0 0),linear-gradient(to left,#000 calc(100% - 84px),transparent calc(100% - 38px)); mask-image:linear-gradient(#000 0 0),linear-gradient(to left,#000 calc(100% - 84px),transparent calc(100% - 38px)); }
  b { position:absolute; inset-inline-end:0; bottom:0; color:#f1f1f3; font-weight:600; }
  .description:hover { color:#d6d6dc; } .description:hover b { text-decoration:underline; }
  .description:focus-visible { outline:2px solid var(--sideb-highlight); outline-offset:3px; }
</style>
