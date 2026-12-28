<script lang="ts">
  import { onMount, tick } from 'svelte';
  import { t } from '$lib/i18n';
  import type { MenuAction, MenuItem } from '$lib/menu/types';
  import { liquidGlass } from '$lib/glass/liquidGlass';
  import { interfaceZoom } from '$lib/appearance/zoom';
  import MenuIcon from './MenuIcon.svelte';

  interface Props {
    items: MenuItem[];
    x: number;
    y: number;
    /** Control that opened the menu; without it the menu opens at the pointer (right click). */
    anchor?: HTMLElement | null;
    /** Row or control the menu acts on: it stays marked while the menu is open. */
    source?: HTMLElement | null;
    onAction: (action: MenuAction) => void;
    onClose: () => void;
  }
  let { items, x, y, anchor = null, source = null, onAction, onClose }: Props = $props();
  let layer: HTMLDivElement;
  let left = $state(0);
  let top = $state(0);
  let expandedId = $state<string | null>(null);
  let submenuOnLeft = $state(false);
  let submenuLeft = $state(0);
  let submenuTop = $state(0);
  let activeIndex = $state(0);
  let closed = false;
  const enabled = (list: MenuItem[]) => list.filter((item) => !item.separator && !item.disabled);
  const rootEnabled = $derived(enabled(items));
  const submenu = $derived(items.find((item) => item.id === expandedId)?.children ?? []);
  const activeItems = $derived(expandedId ? enabled(submenu) : rootEnabled);

  function focusItem(index: number, list = activeItems) {
    if (!list.length) return;
    activeIndex = (index + list.length) % list.length;
    const id = list[activeIndex].id;
    void tick().then(() => {
      const button = Array.from(layer?.querySelectorAll<HTMLButtonElement>('[data-menu-id]') ?? []).find((item) => item.dataset.menuId === id);
      button?.focus();
    });
  }
  function close() {
    if (closed) return;
    closed = true;
    onClose();
  }
  function choose(item: MenuItem) {
    if (item.disabled || item.separator) return;
    if (item.children?.length) { expandedId = item.id; activeIndex = 0; focusItem(0, enabled(item.children)); placeSubmenu(); return; }
    if (!item.action) return;
    onAction(item.action);
    closed = true;
    onClose();
  }
  function onKeydown(event: KeyboardEvent) {
    if (event.key === 'Escape') { event.preventDefault(); close(); return; }
    if (event.key === 'ArrowDown' || event.key === 'ArrowUp') {
      event.preventDefault(); focusItem(activeIndex + (event.key === 'ArrowDown' ? 1 : -1)); return;
    }
    if (event.key === 'Home' || event.key === 'End') {
      event.preventDefault(); focusItem(event.key === 'Home' ? 0 : activeItems.length - 1); return;
    }
    if (event.key === 'ArrowRight' && !expandedId) {
      const item = rootEnabled[activeIndex];
      if (item?.children?.length) { event.preventDefault(); expandedId = item.id; activeIndex = 0; focusItem(0, enabled(item.children)); placeSubmenu(); }
      return;
    }
    if (event.key === 'ArrowLeft' && expandedId) {
      event.preventDefault(); const parent = expandedId; expandedId = null;
      const parentIndex = rootEnabled.findIndex((item) => item.id === parent); focusItem(parentIndex, rootEnabled);
    }
    if (event.key === 'Enter' || event.key === ' ') {
      const item = activeItems[activeIndex];
      if (item) { event.preventDefault(); choose(item); }
    }
  }
  function outsideClick(event: MouseEvent) {
    if (event.target instanceof Node && !layer?.contains(event.target)) close();
  }
  /** Measured in window pixels, written in the scaled ones of the interface. */
  function moveTo(x: number, y: number) { const zoom = interfaceZoom(layer); left = x / zoom; top = y / zoom; }
  function place() {
    if (!layer) return;
    const rect = layer.getBoundingClientRect(), edge = 8, gap = 6;
    const maxLeft = window.innerWidth - rect.width - edge, maxTop = window.innerHeight - rect.height - edge;
    const button = anchor?.isConnected ? anchor.getBoundingClientRect() : null;
    if (!button || (!button.width && !button.height)) {
      moveTo(Math.max(edge, Math.min(x, maxLeft)), Math.max(edge, Math.min(y, maxTop)));
      return;
    }
    // Below the button, or above it when there is no room (the playback bar). Beside it only when neither fits.
    // Above means over the whole playback bar, never on top of its progress (BAR-03).
    const roof = anchor!.closest('.player-bar')?.getBoundingClientRect().top ?? button.top;
    const below = button.bottom + gap, above = roof - rect.height - gap;
    const beside = below > maxTop && above < edge;
    const across = beside ? (button.right + gap <= maxLeft ? button.right + gap : button.left - rect.width - gap)
      : button.left <= maxLeft ? button.left : button.right - rect.width;
    const down = beside ? button.top : below <= maxTop ? below : above;
    moveTo(Math.max(edge, Math.min(across, maxLeft)), Math.max(edge, Math.min(down, maxTop)));
  }
  function placeSubmenu() {
    void tick().then(() => {
      if (!layer || !expandedId) return;
      const trigger = Array.from(layer.querySelectorAll<HTMLButtonElement>('[data-menu-id]')).find((item) => item.dataset.menuId === expandedId);
      const submenuElement = layer?.querySelector<HTMLElement>('.submenu');
      if (!trigger || !submenuElement) return;
      const triggerRect = trigger.getBoundingClientRect();
      const submenuRect = submenuElement.getBoundingClientRect();
      submenuOnLeft = triggerRect.right + submenuRect.width + 5 > window.innerWidth - 8;
      const zoom = interfaceZoom(layer);
      submenuLeft = Math.max(8, Math.min(submenuOnLeft ? triggerRect.left - submenuRect.width - 5 : triggerRect.right + 5, window.innerWidth - submenuRect.width - 8)) / zoom;
      submenuTop = Math.max(8, Math.min(triggerRect.top, window.innerHeight - submenuRect.height - 8)) / zoom;
    });
  }

  onMount(() => {
    source?.setAttribute('data-menu-origin', '');
    place();
    focusItem(0, rootEnabled);
    document.addEventListener('pointerdown', outsideClick, true);
    window.addEventListener('resize', place);
    return () => { source?.removeAttribute('data-menu-origin'); document.removeEventListener('pointerdown', outsideClick, true); window.removeEventListener('resize', place); };
  });
  $effect(() => {
    x; y; anchor; items;
    void tick().then(place);
  });
</script>

<div class="menu-layer" use:liquidGlass={'sheet'} data-glass-under bind:this={layer} style:left={`${left}px`} style:top={`${top}px`}>
  <ul class="menu" role="menu" aria-label={$t('windows.menu.actions')} onkeydown={onKeydown}>
    {#each items as item (item.id)}
      {#if item.separator}
        <li class="separator" role="separator"></li>
      {:else}
        <li class="menu-entry" role="none" onmouseenter={() => { if (item.children?.length) { expandedId = item.id; activeIndex = 0; placeSubmenu(); } }}>
          <button class="menu-item" class:danger={item.danger} class:open={expandedId === item.id} type="button" role={item.checked === undefined ? 'menuitem' : 'menuitemradio'} aria-checked={item.checked} tabindex="-1" data-menu-id={item.id}
            aria-disabled={item.disabled || undefined} aria-haspopup={item.children?.length ? 'menu' : undefined}
            aria-expanded={item.children?.length ? expandedId === item.id : undefined}
            disabled={item.disabled} onclick={() => choose(item)}>
            <span class="item-content"><MenuIcon name={item.icon} /><span>{item.label}</span></span><span class="trail" aria-hidden="true">{item.children?.length ? '›' : item.checked ? '✓' : ''}</span>
          </button>
          {#if item.children?.length && expandedId === item.id}
            <ul class="menu submenu" use:liquidGlass={'sheet'} style:left={`${submenuLeft}px`} style:top={`${submenuTop}px`} role="menu" aria-label={item.label}>
              {#each item.children as child (child.id)}
                {#if child.separator}<li class="separator" role="separator"></li>{:else}
                  <li role="none"><button class="menu-item" type="button" role={child.checked === undefined ? 'menuitem' : 'menuitemradio'} tabindex="-1" data-menu-id={child.id}
                    aria-disabled={child.disabled || undefined} aria-checked={child.checked === undefined ? undefined : child.checked}
                    disabled={child.disabled} onclick={() => choose(child)}>
                    <span class="item-content"><MenuIcon name={child.icon} /><span>{child.label}</span></span><span class="trail" aria-hidden="true">{child.checked ? '✓' : ''}</span>
                  </button></li>
                {/if}
              {/each}
            </ul>
          {/if}
        </li>
      {/if}
    {/each}
  </ul>
</div>

<style>
  .menu-layer { position: fixed; z-index: 1000; min-width: 208px; max-width: min(320px, calc(100vw - 16px)); }
  .menu { box-sizing: border-box; min-width: 208px; max-width: min(320px, calc(100vw - 16px)); max-height: min(420px, calc(100vh - 16px)); overflow: auto; margin: 0; padding: 5px; list-style: none; border: 1px solid rgb(255 255 255 / 12%); border-radius: 9px; color: #f3f1f2; background: #29292f; box-shadow: 0 10px 30px rgb(0 0 0 / 45%); font: 13px/1.35 var(--sideb-font-family); }
  .menu-entry { position: relative; }
  .menu-item { display: flex; width: 100%; min-height: 32px; align-items: center; justify-content: space-between; gap: 20px; padding: 6px 9px; border: 0; border-radius: 5px; color: inherit; background: transparent; text-align: left; font: inherit; cursor: pointer; white-space: nowrap; }
  .item-content { display: flex; min-width: 0; align-items: center; gap: 9px; }
  .menu-item:hover:not(:disabled), .menu-item:focus-visible { outline: 0; background: rgb(255 255 255 / 9%); }
  .menu-item.open { background: rgb(255 255 255 / 9%); }
  .menu-item.danger { color: #f08d92; } .menu-item.danger:hover:not(:disabled), .menu-item.danger:focus-visible { background: rgb(220 70 80 / 20%); color: #ffb0b4; }
  .menu-item:disabled { color: rgb(255 255 255 / 42%); cursor: default; }
  .trail { color: rgb(255 255 255 / 65%); }
  .separator { height: 1px; margin: 4px 6px; background: rgb(255 255 255 / 10%); }
  /* The «…» that opened the menu stays visible although the pointer left its row or card. */
  :global(button[data-menu-origin]) { opacity: 1 !important; }
  .submenu { position: fixed; z-index: 1; }
  /* The glass goes under the whole layer: on the list itself it would clip the submenu. */
  .menu-layer:global([data-liquid-glass]) { border-radius: 9px; }
  .menu-layer:global([data-liquid-glass]) > .menu { border-color: transparent; background: none; box-shadow: none; }
</style>
