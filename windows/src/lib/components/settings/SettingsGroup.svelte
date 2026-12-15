<script lang="ts">
  import type { Snippet } from 'svelte';
  interface Props { title?: string; footer?: string; children: Snippet }
  let { title, footer, children }: Props = $props();
  const id = $props.id();
</script>
<section class="group" aria-labelledby={title ? `${id}-title` : undefined} aria-describedby={footer ? `${id}-footer` : undefined}>
  {#if title}<h3 id={`${id}-title`}>{title}</h3>{/if}
  <div class="rows">{@render children()}</div>
  {#if footer}<p id={`${id}-footer`} class="footer">{footer}</p>{/if}
</section>
<style>
  .group { display:flex; flex-direction:column; gap:8px; min-width:0; }
  .rows {
    overflow:hidden;
    border:1px solid rgb(255 255 255 / 8%);
    border-radius:12px;
    background:rgb(255 255 255 / 3.2%);
    box-shadow:inset 0 1px 0 rgb(255 255 255 / 3%);
  }
  .rows > :global(:not([data-flush])) { padding:13px 16px; }
  .rows > :global(:not(:first-child)) { border-top:1px solid rgb(255 255 255 / 6%); }
  /* A section component that renders nothing (not installed, unavailable) must not leave an empty card. */
  .group:has(.rows > :global(.slot:only-child:empty)) { display:none; }
  h3 {
    margin:0;
    padding:0 4px;
    font-size:11px;
    font-weight:600;
    line-height:15px;
    letter-spacing:0.055em;
    text-transform:uppercase;
    color:rgb(255 255 255 / 46%);
  }
  .footer {
    margin:0;
    padding:0 4px;
    font-size:11.5px;
    line-height:16px;
    color:rgb(255 255 255 / 46%);
    white-space:pre-line;
  }
</style>
