<script lang="ts" module>
  export interface ChoiceGroup { label?: string; value: string; options: { value: string; label: string }[]; onSelect: (value: string) => void }
</script>
<script lang="ts">
  import { tick, type Snippet } from 'svelte';
  import { liquidGlass } from '$lib/glass/liquidGlass';
  import { interfaceZoom } from '$lib/appearance/zoom';
  import ControlButton from './ControlButton.svelte';

  /** The app's own «pick one» menu: sorting a playlist or the library and the region of the charts (PLA-10, CON-11). */
  interface Props {
    /** Name of the menu. */ label: string; /** Name of the button, with the current choice. */ triggerLabel: string;
    groups: ChoiceGroup[]; disabled?: boolean; selected?: boolean; iconOnly?: boolean; class?: string; children: Snippet; [key: `data-${string}`]: unknown;
  }
  let { label, triggerLabel, groups, disabled = false, selected = false, iconOnly = false, class: className = '', children, ...attributes }: Props = $props();
  let open = $state(false);
  let trigger = $state<HTMLButtonElement>();
  let panel = $state<HTMLDivElement>();
  let left = $state(0), top = $state(0), maxHeight = $state<number | null>(null);
  let typed = '', typedAt = 0;
  const id = $props.id();

  async function toggle() {
    if (open) { close(true); return; }
    open = true; await tick();
    if (!panel || !trigger) return;
    // Top layer: neither the page scroller nor the playback bar can cut it.
    panel.showPopover?.();
    const anchor = trigger.getBoundingClientRect();
    const zoom = interfaceZoom(panel);
    const margin = 12, gap = 8;
    const below = window.innerHeight - anchor.bottom - gap - margin;
    const above = anchor.top - gap - margin;
    const openAbove = below < 220 && above > below;
    // Open below its trigger (or above only when near the bottom) without climbing over the trigger or heading.
    maxHeight = Math.floor(Math.max(120, Math.min(440 * zoom, openAbove ? above : below)) / zoom);
    await tick();
    if (!open || !panel || !trigger) return;
    const box = panel.getBoundingClientRect();
    const alignLeft = anchor.left < window.innerWidth / 2 && anchor.left + box.width <= window.innerWidth - margin;
    const rawLeft = alignLeft ? anchor.left : anchor.right - box.width;
    left = Math.max(margin, Math.min(rawLeft, window.innerWidth - box.width - margin)) / zoom;
    top = Math.max(margin, Math.min(openAbove ? anchor.top - gap - box.height : anchor.bottom + gap, window.innerHeight - box.height - margin)) / zoom;
    const current = panel.querySelector<HTMLElement>('[aria-checked=true]') ?? panel.querySelector<HTMLElement>('button');
    current?.focus({ preventScroll: true });
    // A long list opens on the chosen one, like the native picker did.
    if (current && panel.scrollHeight > panel.clientHeight) panel.scrollTop = current.offsetTop - (panel.clientHeight - current.offsetHeight) / 2;
  }
  function close(focus = false) { if (!open) return; open = false; if (focus) trigger?.focus(); }
  function choose(action: () => void) { close(true); action(); }
  function keydown(event: KeyboardEvent) {
    if (event.key === 'Escape') { event.preventDefault(); event.stopPropagation(); close(true); return; }
    if (event.key === 'Tab') { close(true); return; }
    if (!panel) return;
    const items = [...panel.querySelectorAll<HTMLElement>('button')], index = items.indexOf(document.activeElement as HTMLElement);
    if (event.key.length === 1 && event.key !== ' ' && !event.ctrlKey && !event.altKey && !event.metaKey) {
      // Typing jumps to the option that starts with those letters.
      typed = event.timeStamp - typedAt > 800 ? event.key : typed + event.key; typedAt = event.timeStamp;
      const start = typed.length === 1 ? index + 1 : index, wanted = plain(typed);
      const match = items.map((_, step) => items[(start + step) % items.length]).find(item => plain(item.textContent ?? '').startsWith(wanted));
      if (match) { event.preventDefault(); match.focus(); }
      return;
    }
    if (!['ArrowDown', 'ArrowUp', 'Home', 'End'].includes(event.key)) return;
    event.preventDefault();
    items[event.key === 'Home' ? 0 : event.key === 'End' ? items.length - 1 : (index + (event.key === 'ArrowDown' ? 1 : -1) + items.length) % items.length]?.focus();
  }
  const plain = (text: string) => text.trim().normalize('NFD').replace(/\p{M}/gu, '').toLocaleLowerCase();
  function outside(event: PointerEvent) { if (open && event.target instanceof Node && !panel?.contains(event.target) && !trigger?.contains(event.target)) close(); }
</script>
<svelte:window onpointerdown={outside} onresize={() => close()} onwheel={event => { if (open && !(event.target instanceof Node && panel?.contains(event.target))) close(); }} />

<ControlButton bind:element={trigger} {iconOnly} {disabled} {selected} class={className} {...attributes} aria-haspopup="menu" aria-expanded={open} aria-controls={open ? id : undefined}
  aria-label={triggerLabel} title={triggerLabel} onclick={toggle}>{@render children()}</ControlButton>
{#if open}
  <div use:liquidGlass={'sheet'} bind:this={panel} {id} class="choice-menu" popover="manual" role="menu" tabindex="-1" aria-label={label} style:left={`${left}px`} style:top={`${top}px`} style:max-height={maxHeight ? `${maxHeight}px` : undefined} onkeydown={keydown}>
    {#each groups as group, index (index)}
      <div role="group" aria-labelledby={group.label ? `${id}-${index}` : undefined}>{#if group.label}<p id={`${id}-${index}`}>{group.label}</p>{/if}
        {#each group.options as option (option.value)}{@const checked = group.value === option.value}
          <button type="button" role="menuitemradio" aria-checked={checked} tabindex="-1" data-value={option.value} onclick={() => choose(() => group.onSelect(option.value))}><svg viewBox="0 0 16 16" aria-hidden="true">{#if checked}<path d="m3.5 8.5 3 3 6-7" />{/if}</svg>{option.label}</button>
        {/each}</div>
    {/each}
  </div>
{/if}
<style>
  .choice-menu { position:fixed; inset:auto; box-sizing:border-box; width:264px; max-height:min(440px, calc(100dvh - 24px)); margin:0; padding:6px; overflow:auto; overscroll-behavior:contain; border:1px solid rgb(255 255 255 / 12%); border-radius:12px; color:#f1f1f4; background:#2a2a2f; box-shadow:0 14px 40px rgb(0 0 0 / 45%); outline:0; }
  [role=group] + [role=group] { margin-top:6px; padding-top:6px; border-top:1px solid rgb(255 255 255 / 10%); }
  p { margin:0; padding:6px 10px 4px; color:#a9a9b1; font-size:12px; line-height:16px; font-weight:600; }
  button { display:flex; align-items:center; gap:8px; width:100%; height:32px; padding:0 10px; border:0; border-radius:7px; color:inherit; background:none; font:inherit; font-size:13.5px; text-align:start; cursor:pointer; }
  button:hover, button:focus-visible { background:rgb(255 255 255 / 10%); outline:0; }
  button[aria-checked=true] { font-weight:600; }
  svg { flex:none; width:16px; height:16px; fill:none; stroke:var(--sideb-highlight); stroke-width:1.9; stroke-linecap:round; stroke-linejoin:round; }
  @media (max-height:700px) { button { height:28px; } p { padding-block:4px 2px; } }
  @media (forced-colors:active) { button:focus-visible { outline:2px solid Highlight; } }
</style>
