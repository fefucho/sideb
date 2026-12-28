<script lang="ts">
  import type { Snippet } from 'svelte';
  /** `intro` explains the whole group before its rows; `footer` is for notes that apply to every row. */
  interface Props { title?: string; intro?: string; footer?: string; settingId?: string; children: Snippet }
  let { title, intro, footer, settingId, children }: Props = $props();
  const id = $props.id();
  const describedBy = $derived([intro && `${id}-intro`, footer && `${id}-footer`].filter(Boolean).join(' ') || undefined);
</script>
<section class="group" data-setting-id={settingId} aria-labelledby={title ? `${id}-title` : undefined} aria-describedby={describedBy}>
  {#if title}<h3 id={`${id}-title`}>{title}</h3>{/if}
  {#if intro}<p id={`${id}-intro`} class="note intro">{intro}</p>{/if}
  <div class="rows">{@render children()}</div>
  {#if footer}<p id={`${id}-footer`} class="note">{footer}</p>{/if}
</section>
<style>
  .group { display:flex; flex-direction:column; gap:8px; min-width:0; scroll-margin-top:12px; }
  .rows {
    overflow:hidden;
    border:1px solid rgb(255 255 255 / 8%);
    border-radius:12px;
    background:rgb(255 255 255 / 3.2%);
    box-shadow:inset 0 1px 0 rgb(255 255 255 / 3%);
    transition:border-color 220ms ease;
  }
  .group:global([data-highlighted='true']) .rows { border-color:var(--sideb-highlight, #d06c70); }
  /* Rows bring their own padding; anything else dropped in the card gets the same margins. */
  .rows > :global(:not([data-flush])) { padding:12px 16px; }
  .rows > :global(:not(:first-child)) { border-top:1px solid rgb(255 255 255 / 6%); }
  h3 {
    margin:0;
    padding:0 4px;
    font-size:11px;
    font-weight:600;
    line-height:15px;
    letter-spacing:0.055em;
    text-transform:uppercase;
    color:rgb(255 255 255 / 60%);
  }
  .note {
    margin:0;
    padding:0 4px;
    font-size:12px;
    line-height:17px;
    color:rgb(255 255 255 / 56%);
    white-space:pre-line;
  }
  .intro { margin-top:-4px; padding-bottom:2px; }
</style>
