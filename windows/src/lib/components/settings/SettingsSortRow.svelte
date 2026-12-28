<script lang="ts" module>
  /** One drag at a time in the whole app; `list` keeps rows of one list from landing in another. */
  let drag = $state<{ list: string; from: number; over: number | null } | null>(null);
</script>
<script lang="ts">
  import { tick } from 'svelte';
  import { t } from '$lib/i18n';
  import SettingsSwitch from './SettingsSwitch.svelte';

  /** The one sortable row of Settings: drag it, use its arrows, or press ↑/↓ on the handle (CFG-20). */
  interface Props {
    list: string;
    itemId: string;
    title: string;
    subtitle?: string;
    badge?: string;
    badgeStrong?: boolean;
    rank?: string;
    index: number;
    count: number;
    checked: boolean;
    switchLabel?: string;
    settingId?: string;
    onMove: (from: number, to: number) => void;
    onToggle: (checked: boolean) => void;
  }
  let { list, itemId, title, subtitle, badge, badgeStrong = false, rank, index, count, checked, switchLabel, settingId, onMove, onToggle }: Props = $props();
  const id = $props.id();
  let row = $state<HTMLElement>();
  const mine = $derived(drag?.list === list ? drag : null);
  const target = $derived(!!mine && mine.over === index && mine.from !== index);

  function handleKey(event: KeyboardEvent) {
    if (event.altKey || event.ctrlKey || event.metaKey || !['ArrowUp', 'ArrowDown'].includes(event.key)) return;
    event.preventDefault();
    const to = index + (event.key === 'ArrowUp' ? -1 : 1);
    if (to < 0 || to >= count) return;
    const scope = row?.closest('[data-sort-list]');
    onMove(index, to);
    void tick().then(() => [...(scope?.querySelectorAll<HTMLElement>('[data-sort-id]') ?? [])].find(item => item.dataset.sortId === itemId)?.querySelector<HTMLElement>('.handle')?.focus());
  }
</script>
<!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
<div bind:this={row} class="sort-row" class:plain={!subtitle} class:off={!checked} class:dragging={mine?.from === index} class:before={target && mine!.from > index} class:after={target && mine!.from < index}
  role="listitem" aria-labelledby={`${id}-name`} data-flush data-sort-id={itemId} data-setting-id={settingId} draggable="true"
  ondragstart={event => { drag = { list, from: index, over: null }; event.dataTransfer?.setData('text/plain', title); if (event.dataTransfer) event.dataTransfer.effectAllowed = 'move'; }}
  ondragend={() => { drag = null; }}
  ondragover={event => { if (mine) { event.preventDefault(); if (mine.over !== index) mine.over = index; } }}
  ondrop={event => { event.preventDefault(); const from = mine?.from; drag = null; if (from !== undefined && from !== index) onMove(from, index); }}>
  <button type="button" class="handle" aria-label={$t('settings.dragAX', [title])} title={$t('settings.drag', [title])} onkeydown={handleKey}>
    <svg viewBox="0 0 12 12" aria-hidden="true"><path d="M2 3.5h8M2 6h8M2 8.5h8" /></svg>
  </button>
  {#if rank}<span class="rank" aria-hidden="true">{rank}</span>{/if}
  <div class="text">
    <div class="heading">
      <span class="name" id={`${id}-name`} {title}>{title}</span>
      {#if badge}<span class="badge" class:strong={badgeStrong}>{badge}</span>{/if}
    </div>
    {#if subtitle}<span class="about" id={`${id}-about`}>{subtitle}</span>{/if}
  </div>
  <div class="steps">
    <button type="button" class="step" aria-label={$t('settings.up', [title])} title={$t('settings.up', [title])} disabled={index === 0} onclick={() => onMove(index, index - 1)}><svg viewBox="0 0 12 12" aria-hidden="true"><path d="M2.5 7.5 6 4l3.5 3.5" /></svg></button>
    <button type="button" class="step" aria-label={$t('settings.down', [title])} title={$t('settings.down', [title])} disabled={index >= count - 1} onclick={() => onMove(index, index + 1)}><svg viewBox="0 0 12 12" aria-hidden="true"><path d="M2.5 4.5 6 8l3.5-3.5" /></svg></button>
  </div>
  <SettingsSwitch label={switchLabel} labelledby={`${id}-name`} describedby={subtitle ? `${id}-about` : undefined} {checked} onChange={onToggle} />
</div>
<style>
  .sort-row { display:flex; align-items:center; gap:10px; box-sizing:border-box; min-width:0; min-height:56px; padding:8px 16px 8px 10px; cursor:grab; transition:background-color 120ms ease-out, opacity 120ms ease-out, box-shadow 220ms ease; }
  .sort-row.plain { min-height:44px; padding-block:4px; }
  .sort-row:hover { background:rgb(255 255 255 / 2.5%); }
  .dragging { opacity:.45; }
  .before { box-shadow:inset 0 2px 0 var(--sideb-highlight, #d06c70); }
  .after { box-shadow:inset 0 -2px 0 var(--sideb-highlight, #d06c70); }
  .sort-row:global([data-highlighted='true']) {
    background:color-mix(in srgb, var(--sideb-accent, #a33d45) 18%, transparent);
    box-shadow:inset 3px 0 0 var(--sideb-highlight, #d06c70);
  }
  button { border:0; color:inherit; font:inherit; cursor:pointer; }
  .handle, .step { display:inline-flex; align-items:center; justify-content:center; flex:none; padding:0; border-radius:6px; background:transparent; color:rgb(255 255 255 / 56%); }
  .handle { width:22px; height:28px; cursor:grab; }
  .step { width:26px; height:28px; }
  .steps { display:flex; flex:none; margin-right:4px; }
  .handle:hover, .step:hover:not(:disabled) { background:rgb(255 255 255 / 10%); color:#fff; }
  .step:disabled { opacity:.28; cursor:default; }
  .handle:focus-visible, .step:focus-visible { outline:2px solid var(--sideb-highlight, #d06c70); outline-offset:-1px; }
  .rank { display:inline-flex; align-items:center; justify-content:center; flex:none; box-sizing:border-box; min-width:22px; height:20px; padding:0 6px; border-radius:999px; background:rgb(255 255 255 / 10%); font-size:11px; font-weight:600; font-variant-numeric:tabular-nums; color:#f3f3f6; }
  .text { display:flex; flex-direction:column; gap:2px; flex:1 1 auto; min-width:0; }
  .heading { display:flex; align-items:center; gap:8px; min-width:0; }
  .name { min-width:0; overflow:hidden; text-overflow:ellipsis; white-space:nowrap; font-size:13.5px; font-weight:500; line-height:18px; letter-spacing:-0.006em; color:#f4f4f7; }
  .about { font-size:12px; line-height:17px; color:rgb(255 255 255 / 56%); text-wrap:pretty; }
  .off .name, .off .about, .off .rank, .off .badge { opacity:.6; }
  .badge { flex:none; padding:1px 6px; border-radius:4px; font-size:10.5px; font-weight:600; line-height:15px; background:rgb(255 255 255 / 9%); color:#c3c3cb; }
  .badge.strong { background:color-mix(in srgb, var(--sideb-accent, #a33d45) 35%, transparent); color:#fff; }
  svg { width:12px; height:12px; fill:none; stroke:currentColor; stroke-width:1.5; stroke-linecap:round; stroke-linejoin:round; }
  @media (prefers-reduced-motion:reduce) { .sort-row { transition:none; } }
</style>
