<script lang="ts">
  import { onDestroy, onMount, tick, untrack } from 'svelte';
  import { t } from '$lib/i18n';
  import { liquidGlass } from '$lib/glass/liquidGlass';
  import { overlayScrollbar } from '$lib/scroll/overlayScrollbar';
  import type { CollectionKind, HomeSettings } from '$lib/home/settings';
  import AccountSettings from '../settings/AccountSettings.svelte';
  import AppearanceSettings from '../settings/AppearanceSettings.svelte';
  import GeneralSettings from '../settings/GeneralSettings.svelte';
  import HomeFeedSettings from '../settings/HomeFeedSettings.svelte';
  import LyricsSettings from '../settings/LyricsSettings.svelte';
  import PlaybackSettings from '../settings/PlaybackSettings.svelte';
  import SettingsIcon from '../settings/SettingsIcon.svelte';
  import ShortcutsSettings from '../settings/ShortcutsSettings.svelte';
  import StorageSettings from '../settings/StorageSettings.svelte';
  import VisualProviderSettings from '../settings/VisualProviderSettings.svelte';
  import {
    highlightParts,
    searchGroups,
    settingsCategories,
    settingsSectionKey,
    settingsSections,
    type SettingsCategoryDefinition,
    type SettingsCategoryId,
    type SettingsSearchItem,
  } from '../settings/settingsCategories';

  interface Category { key: string; title: string }
  interface Props {
    settings: HomeSettings;
    kind: CollectionKind;
    categories: Category[];
    libraryError: string | null;
    onChange: (settings: HomeSettings) => void;
    onKind: (kind: CollectionKind) => void;
    onRetryLibrary: () => void;
    onClose: () => void;
    exponentialVolume?: boolean;
    volumeModePending?: boolean;
    onExponentialVolume?: (enabled: boolean) => void;
    initialCategory?: SettingsCategoryId;
  }

  let {
    settings,
    kind,
    categories,
    libraryError,
    onChange,
    onKind,
    onRetryLibrary,
    onClose,
    exponentialVolume = false,
    volumeModePending = false,
    onExponentialVolume,
    initialCategory = 'general',
  }: Props = $props();

  const detailSelector = '.settings-detail';
  const focusable = 'button:not(:disabled), a[href], input:not(:disabled), select:not(:disabled), textarea:not(:disabled), [tabindex]:not([tabindex="-1"])';

  let selected = $state<SettingsCategoryId>(untrack(() => initialCategory));
  let query = $state('');
  let close: HTMLButtonElement;
  let dialog: HTMLElement;
  let detailEl: HTMLElement;
  let search: HTMLInputElement;
  let nav: HTMLElement;
  let pressedScrim = false;
  let highlightTimer: ReturnType<typeof setTimeout> | null = null;
  let highlightedEl: HTMLElement | null = null;

  let scrolled = $state(false);
  const searching = $derived(query.trim().length > 0);
  const groups = $derived(searching ? searchGroups(query, key => $t(key)) : []);
  const current = $derived(settingsCategories.find(category => category.id === selected) ?? settingsCategories[0]);

  onMount(() => { close.focus(); });
  onDestroy(() => { clearHighlight(); });

  function clearHighlight() {
    if (highlightTimer) { clearTimeout(highlightTimer); highlightTimer = null; }
    if (highlightedEl) { highlightedEl.removeAttribute('data-highlighted'); highlightedEl = null; }
  }

  async function jumpToSetting(item: SettingsSearchItem) {
    clearHighlight();
    selected = item.category;
    scrolled = false;
    await tick();
    if (!detailEl) return;
    const target = detailEl.querySelector<HTMLElement>(`[data-setting-id="${item.id}"]`);
    if (!target) {
      detailEl.scrollTop = 0;
      return;
    }
    if (typeof target.scrollIntoView === 'function') {
      target.scrollIntoView({ behavior: 'smooth', block: 'center' });
    }
    target.setAttribute('data-highlighted', 'true');
    highlightedEl = target;
    highlightTimer = setTimeout(() => { clearHighlight(); }, 1800);
  }

  function selectCategory(id: SettingsCategoryId) {
    clearHighlight();
    selected = id;
    scrolled = false;
    if (detailEl) detailEl.scrollTop = 0;
  }

  function onWindowKey(event: KeyboardEvent) {
    if (event.defaultPrevented) return;
    if (event.key === 'Escape') {
      event.preventDefault();
      event.stopPropagation();
      if (event.target === search && query) { query = ''; return; }
      onClose();
      return;
    }
    if (event.key === '/' && !event.ctrlKey && !event.metaKey && !event.altKey) {
      const active = document.activeElement;
      const inner = active?.closest('[role="dialog"], [role="alertdialog"]');
      if (inner && inner !== dialog) return;
      const isTyping = active instanceof HTMLInputElement || active instanceof HTMLTextAreaElement || active instanceof HTMLSelectElement;
      if (!isTyping) {
        event.preventDefault();
        search?.focus();
      }
    }
  }

  function onSearchKey(event: KeyboardEvent) {
    if (event.key !== 'Enter' || !searching) return;
    const setting = groups.find(group => group.items.length)?.items[0].item;
    if (setting) { event.preventDefault(); void jumpToSetting(setting); }
    else if (groups[0]) { event.preventDefault(); selectCategory(groups[0].category.id); }
  }

  /** Modal focus trap: Tab cycles inside the panel; focus never reaches the page behind. */
  function trapFocus(event: KeyboardEvent) {
    if (event.key !== 'Tab' || event.defaultPrevented || event.isComposing) return;
    const items = [...dialog.querySelectorAll<HTMLElement>(focusable)].filter(element => !element.closest('[hidden], [inert]') && getComputedStyle(element).display !== 'none');
    const first = items[0], last = items.at(-1);
    if (!first || !last) { event.preventDefault(); dialog.focus(); }
    else if (event.shiftKey && (document.activeElement === first || !dialog.contains(document.activeElement))) { event.preventDefault(); last.focus(); }
    else if (!event.shiftKey && (document.activeElement === last || !dialog.contains(document.activeElement))) { event.preventDefault(); first.focus(); }
  }

  function navigate(event: KeyboardEvent) {
    if (event.altKey || event.ctrlKey || event.metaKey || !['ArrowUp', 'ArrowDown', 'Home', 'End'].includes(event.key)) return;
    const items = [...nav.querySelectorAll<HTMLButtonElement>('button.item, button.match-item')];
    if (!items.length) return;
    const index = items.indexOf(document.activeElement as HTMLButtonElement);
    const next = event.key === 'Home' ? 0 : event.key === 'End' ? items.length - 1 : Math.max(0, Math.min(items.length - 1, (index < 0 ? 0 : index) + (event.key === 'ArrowDown' ? 1 : -1)));
    event.preventDefault();
    items[next].focus();
  }
</script>
<svelte:window onkeydown={onWindowKey} />
{#snippet marked(value: string, lead?: number)}{@const parts = highlightParts(value, query, lead)}{parts[0]}{#if parts[1]}<mark>{parts[1]}</mark>{/if}{parts[2]}{/snippet}
{#snippet categoryItem(category: SettingsCategoryDefinition)}
  <button type="button" class="item" data-category={category.id} aria-current={selected === category.id ? 'page' : undefined} onclick={() => selectCategory(category.id)}>
    <span class="glyph"><SettingsIcon name={category.id} /></span>
    <span class="label">{@render marked($t(category.titleKey))}</span>
  </button>
{/snippet}
<!-- svelte-ignore a11y_click_events_have_key_events, a11y_no_static_element_interactions -->
<div class="scrim" data-settings-root onpointerdown={event => { pressedScrim = event.target === event.currentTarget; }} onclick={event => { if (pressedScrim && event.target === event.currentTarget) onClose(); pressedScrim = false; }}>
  <!-- The title bar only keeps its three buttons while Settings is open; the window is still dragged from here. -->
  <div class="window-drag" data-tauri-drag-region></div>
  <div use:liquidGlass={'sheet'} data-glass-under class="panel" role="dialog" aria-modal="true" aria-label={$t('settings.title')} tabindex="-1" bind:this={dialog} onkeydown={trapFocus}>
    <aside class="side">
      <div class="side-top">
        <span class="modal-title">{$t('settings.title')}</span>
      </div>
      <div class="search" role="search">
        <svg viewBox="0 0 16 16" aria-hidden="true"><circle cx="7" cy="7" r="4.5" /><path d="m10.5 10.5 3 3" /></svg>
        <input type="search" bind:this={search} bind:value={query} onkeydown={onSearchKey} aria-label={$t('settings.searchPlaceholder')} placeholder={$t('settings.searchPlaceholder')} autocomplete="off" spellcheck="false" />
        {#if query}
          <button type="button" class="clear" aria-label={$t('windows.settings.clearSearch')} onclick={() => { query = ''; search.focus(); }}>
            <svg viewBox="0 0 12 12" aria-hidden="true"><path d="m3 3 6 6M9 3 3 9" /></svg>
          </button>
        {:else}
          <span class="slash-hint" aria-hidden="true">/</span>
        {/if}
      </div>
      <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
      <nav class="categories" bind:this={nav} aria-label={$t('windows.settings.categoriesNav')} onkeydown={navigate} use:overlayScrollbar>
        {#if searching}
          {#if !groups.some(group => group.category.id === selected)}
            <div class="section open-section">{@render categoryItem(current)}</div>
          {/if}
          {#each groups as group (group.category.id)}
            <div class="section" role="group" aria-label={$t(group.category.titleKey)}>
              {@render categoryItem(group.category)}
              {#each group.items as match (match.item.id)}
                <button type="button" class="match-item" data-setting-match={match.item.id} onclick={() => void jumpToSetting(match.item)}>
                  <span class="match-title">{@render marked(match.title)}</span>
                  {#if match.detail}<span class="match-detail">{@render marked(match.detail, 14)}</span>{/if}
                </button>
              {/each}
            </div>
          {/each}
          {#if !groups.length}<p class="empty" role="status">{$t('windows.settings.noResults')}</p>{/if}
        {:else}
          {#each settingsSections as section (section)}
            {@const items = settingsCategories.filter(category => category.section === section)}
            {@const title = $t(settingsSectionKey(section))}
            <!-- A lone item with the section's own name («Cuenta › Cuenta») needs no heading. -->
            {@const heading = items.length > 1 || $t(items[0].titleKey) !== title}
            <div class="section" class:untitled={!heading} role="group" aria-label={title}>
              {#if heading}<p class="section-title">{title}</p>{/if}
              {#each items as category (category.id)}{@render categoryItem(category)}{/each}
            </div>
          {/each}
        {/if}
      </nav>
    </aside>

    <section class="detail" aria-labelledby="settings-category-title">
      <header class="pane-header" class:scrolled><h2 id="settings-category-title">{$t(current.titleKey)}</h2>
        <button type="button" class="close" bind:this={close} aria-label={$t('settings.close')} title={$t('settings.close')} onclick={onClose}>
          <svg viewBox="0 0 12 12" aria-hidden="true"><path d="m3 3 6 6M9 3 3 9" /></svg>
        </button></header>
      <div class="settings-detail" bind:this={detailEl} use:overlayScrollbar onscroll={() => { scrolled = detailEl.scrollTop > 4; }}>
        {#key selected}
          <div class="content" data-category={selected}>
            <p class="pane-subtitle">{$t(current.subtitleKey)}</p>
            {#if selected === 'general'}<GeneralSettings />
            {:else if selected === 'playback'}<PlaybackSettings {exponentialVolume} {volumeModePending} {onExponentialVolume} />
            {:else if selected === 'lyrics'}<LyricsSettings />
            {:else if selected === 'appearance'}<AppearanceSettings />
            {:else if selected === 'visualProviders'}<VisualProviderSettings />
            {:else if selected === 'homeFeed'}<HomeFeedSettings {settings} {kind} {categories} {libraryError} {onChange} {onKind} {onRetryLibrary} scrollSelector={detailSelector} />
            {:else if selected === 'account'}<AccountSettings />
            {:else if selected === 'storage'}<StorageSettings />
            {:else}<ShortcutsSettings />{/if}
          </div>
        {/key}
      </div>
    </section>
  </div>
</div>
<style>
  /* Covers the whole window, above the sidebar and the top navigation; the title bar's three buttons stay on top (CFG-04). */
  .scrim {
    position:fixed;
    z-index:210;
    inset:0;
    display:grid;
    grid-template:minmax(0, 1fr) / minmax(0, 1fr);
    place-items:center;
    box-sizing:border-box;
    padding:52px 24px 24px;
    background:rgb(6 6 9 / 62%);
    backdrop-filter:blur(4px);
    container:settings-shell / inline-size;
  }
  .window-drag { position:absolute; inset:0 0 auto; height:32px; }
  /* Same geometry for button, picker and selector inside Settings (CFG-08). */
  .panel {
    --control-radius:8px;
    --control-surface:#29292f;
    --control-hover:#32323a;
    --control-pressed:#232328;
    --control-sheen:none;
    --control-shadow:none;
    --control-toolbar-group-height:32px;
    --control-toolbar-segment-height:26px;
    --control-toolbar-segment-padding:14px;
    --control-group-padding:3px;
    box-sizing:border-box;
    display:grid;
    grid-template:minmax(0, 1fr) / 256px minmax(0, 1fr);
    overflow:hidden;
    color:#f5f5f8;
    width:100%;
    max-width:1240px;
    height:100%;
    max-height:860px;
    background:#17171c;
    border:1px solid rgb(255 255 255 / 10%);
    border-radius:14px;
    box-shadow:0 24px 64px rgb(0 0 0 / 68%), 0 2px 12px rgb(0 0 0 / 40%), inset 0 1px 0 rgb(255 255 255 / 6%);
  }
  .panel :global(.sideb-control) { font-weight:500; padding-inline:14px; }
  .panel :global(.sideb-control-group .sideb-control) { border-radius:5px; }
  .panel :global(.sideb-control.settings-danger) { color:#ff9ca6; }
  .panel :global(.sideb-control.settings-danger:hover:not(:disabled)) { color:#ffc2c8; background-color:rgb(190 60 72 / 28%); border-color:rgb(255 120 134 / 34%); }
  .panel:focus { outline:none; }
  /* Glass: the page has to reach the window, so the veil behind it is lighter and does not blur. */
  .scrim:has(> .panel:global([data-liquid-glass])) { background:rgb(6 6 9 / 38%); backdrop-filter:none; }
  .panel:global([data-liquid-glass]) {
    --control-surface:rgb(255 255 255 / 9%);
    --control-hover:rgb(255 255 255 / 14%);
    --control-pressed:rgb(255 255 255 / 6%);
    --control-shadow:var(--glass-rim);
  }
  .panel:global([data-liquid-glass]) .side { background:rgb(0 0 0 / 14%); }
  .panel:global([data-liquid-glass]) .detail { background:rgb(20 20 24 / 58%); }

  .side {
    display:flex;
    flex-direction:column;
    min-height:0;
    background:#111115;
    border-right:1px solid rgb(255 255 255 / 7%);
  }
  .side-top {
    display:flex;
    align-items:center;
    min-height:28px;
    padding:16px 14px 8px 16px;
  }
  .modal-title {
    font-size:14px;
    font-weight:650;
    letter-spacing:-0.012em;
    color:#f2f2f6;
  }
  button { border:0; color:inherit; font:inherit; cursor:pointer; }
  /* In the window's corner, like every other dialog (CON-15). */
  .close {
    position:absolute;
    top:12px;
    right:12px;
    display:inline-flex;
    align-items:center;
    justify-content:center;
    width:34px;
    height:34px;
    padding:0;
    border-radius:7px;
    background:transparent;
    color:rgb(255 255 255 / 52%);
    transition:background-color 120ms ease, color 120ms ease;
  }
  .close:hover { background:rgb(255 255 255 / 9%); color:#fff; }
  .close:focus-visible { outline:2px solid var(--sideb-highlight, #d06c70); outline-offset:-2px; }
  .close svg { width:14px; height:14px; }
  svg { fill:none; stroke:currentColor; stroke-width:1.65; stroke-linecap:round; stroke-linejoin:round; }

  .search {
    display:flex;
    align-items:center;
    gap:8px;
    box-sizing:border-box;
    height:34px;
    margin:6px 12px 10px;
    padding:0 10px;
    border-radius:9px;
    border:1px solid rgb(255 255 255 / 8%);
    background:rgb(255 255 255 / 4.5%);
    color:rgb(255 255 255 / 48%);
    transition:border-color 140ms ease, background-color 140ms ease;
  }
  .search:focus-within {
    border-color:color-mix(in srgb, var(--sideb-highlight, #d06c70) 75%, transparent);
    background:rgb(255 255 255 / 6%);
    color:rgb(255 255 255 / 72%);
  }
  .search > svg { width:13px; height:13px; flex:none; }
  .search input {
    flex:1;
    min-width:0;
    height:100%;
    border:0;
    padding:0;
    background:transparent;
    color:#f4f4f7;
    font:inherit;
    font-size:12.5px;
    outline:none;
  }
  .search input::placeholder { color:rgb(255 255 255 / 58%); }
  .search input::-webkit-search-cancel-button { display:none; }
  .slash-hint {
    display:inline-flex;
    align-items:center;
    justify-content:center;
    width:18px;
    height:18px;
    border-radius:4px;
    border:1px solid rgb(255 255 255 / 11%);
    background:rgb(255 255 255 / 5%);
    color:rgb(255 255 255 / 58%);
    font-family:inherit;
    font-size:10.5px;
    font-weight:600;
    flex:none;
  }
  .clear {
    display:inline-flex;
    align-items:center;
    justify-content:center;
    flex:none;
    width:18px;
    height:18px;
    padding:0;
    border-radius:50%;
    background:transparent;
    color:inherit;
  }
  .clear:hover { color:#fff; background:rgb(255 255 255 / 12%); }
  .clear svg { width:9px; height:9px; }
  .clear:focus-visible { outline:2px solid var(--sideb-highlight, #d06c70); outline-offset:1px; }

  .categories {
    flex:1;
    min-height:0;
    overflow-y:auto;
    display:flex;
    flex-direction:column;
    gap:16px;
    padding:4px 12px 16px;
  }
  .section { display:flex; flex-direction:column; gap:2px; }
  .section-title {
    margin:0;
    padding:0 10px 4px;
    font-size:11px;
    font-weight:600;
    line-height:14px;
    letter-spacing:0.05em;
    text-transform:uppercase;
    color:rgb(255 255 255 / 60%);
  }
  .item {
    position:relative;
    display:flex;
    align-items:center;
    gap:10px;
    box-sizing:border-box;
    flex:none;
    width:100%;
    height:34px;
    padding:0 10px;
    border-radius:8px;
    background:transparent;
    text-align:left;
    color:rgb(255 255 255 / 72%);
    font-size:13px;
    font-weight:450;
    transition:background-color 120ms ease, color 120ms ease;
  }
  .item:hover { background:rgb(255 255 255 / 5%); color:#f5f5f8; }
  /* Same mark as the main sidebar: tinted name on a lit row (CON-15). */
  .item[aria-current='page'] {
    background:rgb(255 255 255 / 9%);
    color:var(--sideb-highlight, #d06c70);
    font-weight:550;
  }
  .item:focus-visible { outline:2px solid var(--sideb-highlight, #d06c70); outline-offset:-2px; }
  .glyph {
    display:inline-flex;
    width:18px;
    height:18px;
    flex:none;
    align-items:center;
    justify-content:center;
    color:rgb(255 255 255 / 48%);
    transition:color 120ms ease;
  }
  .item:hover .glyph { color:rgb(255 255 255 / 78%); }
  .item[aria-current='page'] .glyph { color:var(--sideb-highlight, #d06c70); }
  .glyph :global(svg) { width:16px; height:16px; }
  .label { min-width:0; overflow:hidden; text-overflow:ellipsis; white-space:nowrap; }

  .untitled { padding-top:12px; border-top:1px solid rgb(255 255 255 / 7%); }
  .open-section { padding-bottom:12px; border-bottom:1px solid rgb(255 255 255 / 7%); }
  /* Results hang from their section, aligned with its name. */
  .match-item {
    display:flex;
    flex-direction:column;
    gap:1px;
    box-sizing:border-box;
    flex:none;
    width:100%;
    padding:6px 10px 6px 38px;
    border-radius:8px;
    background:transparent;
    text-align:left;
    font-size:12.5px;
    line-height:17px;
    color:rgb(255 255 255 / 80%);
    transition:background-color 120ms ease;
  }
  .match-item:hover { background:rgb(255 255 255 / 6%); color:#fff; }
  .match-item:focus-visible { outline:2px solid var(--sideb-highlight, #d06c70); outline-offset:-2px; }
  .match-detail { max-width:100%; overflow:hidden; text-overflow:ellipsis; white-space:nowrap; font-size:11.5px; line-height:16px; color:rgb(255 255 255 / 58%); }
  mark { border-radius:3px; background:color-mix(in srgb, var(--sideb-highlight, #d06c70) 38%, transparent); color:#fff; }

  .empty { margin:4px 0 0; padding:0 10px; font-size:12.5px; color:rgb(255 255 255 / 58%); }

  .detail { display:grid; grid-template-rows:auto minmax(0, 1fr); min-width:0; min-height:0; background:#18181d; container:settings-pane / inline-size; }
  /* The title never scrolls away; content fades out under it instead of being cut (CFG-01). */
  .pane-header {
    position:relative;
    z-index:1;
    box-sizing:border-box;
    width:100%;
    height:60px;
    padding-top:8px;
    border-bottom:1px solid transparent;
    background:#18181d;
    transition:border-color 160ms ease;
  }
  .pane-header::after { content:''; position:absolute; inset:calc(100% + 1px) 0 auto; height:16px; background:linear-gradient(#18181d, rgb(24 24 29 / 0%)); opacity:0; pointer-events:none; transition:opacity 160ms ease; }
  .pane-header.scrolled { border-color:rgb(255 255 255 / 9%); }
  .pane-header.scrolled::after { opacity:1; }
  h2, .content { box-sizing:border-box; width:100%; max-width:740px; margin-inline:auto; padding-inline:36px; }
  h2 { margin-block:0; font-size:22px; line-height:52px; font-weight:650; letter-spacing:-0.02em; color:#f8f8fb; overflow:hidden; text-overflow:ellipsis; white-space:nowrap; }
  .settings-detail { min-width:0; min-height:0; overflow-y:auto; overscroll-behavior:contain; container:settings-detail / inline-size; }
  .content { display:flex; flex-direction:column; gap:22px; padding-bottom:36px; }
  .pane-subtitle { margin:-4px 0 0; font-size:13px; line-height:18px; color:rgb(255 255 255 / 58%); }

  /* Small windows: thinner margins, narrower menu, shorter title (CFG-18). */
  @media (max-width:1100px) { .scrim { padding:44px 12px 12px; } }
  @container settings-shell (max-width:1100px) {
    .panel { grid-template-columns:228px minmax(0, 1fr); }
    .side-top { padding:12px 10px 6px 14px; }
    .search { margin:4px 10px 8px; }
    .categories { gap:12px; padding:2px 10px 12px; }
    .item { height:32px; }
    .match-item { padding-left:36px; }
  }
  @container settings-pane (max-width:900px) {
    .pane-header { height:52px; padding-top:4px; }
    h2 { font-size:20px; line-height:48px; }
    h2, .content { padding-inline:24px; }
    .content { gap:16px; padding-bottom:24px; }
    .content > :global(.stack) { gap:18px; }
  }
  @media (prefers-reduced-transparency:reduce) { .scrim { backdrop-filter:none; } }
</style>
