<script lang="ts">
  import { onDestroy, onMount, tick, untrack } from 'svelte';
  import { t } from '$lib/i18n';
  import type { CollectionKind, HomeSettings } from '$lib/home/settings';
  import AccountSettings from '../settings/AccountSettings.svelte';
  import AppearanceSettings from '../settings/AppearanceSettings.svelte';
  import GeneralSettings from '../settings/GeneralSettings.svelte';
  import HomeFeedSettings from '../settings/HomeFeedSettings.svelte';
  import LyricsSettings from '../settings/LyricsSettings.svelte';
  import LyricsSourcesSettings from '../settings/LyricsSourcesSettings.svelte';
  import PlaybackSettings from '../settings/PlaybackSettings.svelte';
  import SettingsGroup from '../settings/SettingsGroup.svelte';
  import SettingsIcon from '../settings/SettingsIcon.svelte';
  import ShortcutsSettings from '../settings/ShortcutsSettings.svelte';
  import StorageSettings from '../settings/StorageSettings.svelte';
  import VisualProviderSettings from '../settings/VisualProviderSettings.svelte';
  import {
    matchingCategories,
    matchingSettings,
    settingsCategories,
    settingsSectionKey,
    settingsSections,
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

  const matches = $derived(matchingCategories(query, key => $t(key)));
  const settingMatches = $derived(matchingSettings(query, key => $t(key)).slice(0, 8));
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
    if (detailEl) detailEl.scrollTop = 0;
  }

  function categoryTitle(id: SettingsCategoryId): string {
    const def = settingsCategories.find(category => category.id === id);
    return def ? $t(def.titleKey) : '';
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
      const isTyping = active instanceof HTMLInputElement || active instanceof HTMLTextAreaElement || active instanceof HTMLSelectElement;
      if (!isTyping) {
        event.preventDefault();
        search?.focus();
      }
    }
  }

  function onSearchKey(event: KeyboardEvent) {
    if (event.key === 'Enter' && query.trim()) {
      const firstSetting = settingMatches[0];
      if (firstSetting) {
        event.preventDefault();
        void jumpToSetting(firstSetting);
        return;
      }
      const firstCat = matches[0];
      if (firstCat) {
        event.preventDefault();
        selectCategory(firstCat.id);
      }
    }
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
    const items = [...nav.querySelectorAll<HTMLButtonElement>('button.item')];
    if (!items.length) return;
    const index = items.indexOf(document.activeElement as HTMLButtonElement);
    const next = event.key === 'Home' ? 0 : event.key === 'End' ? items.length - 1 : Math.max(0, Math.min(items.length - 1, (index < 0 ? 0 : index) + (event.key === 'ArrowDown' ? 1 : -1)));
    event.preventDefault();
    items[next].focus();
  }
</script>
<svelte:window onkeydown={onWindowKey} />
<!-- svelte-ignore a11y_click_events_have_key_events, a11y_no_static_element_interactions -->
<div class="scrim" onpointerdown={event => { pressedScrim = event.target === event.currentTarget; }} onclick={event => { if (pressedScrim && event.target === event.currentTarget) onClose(); pressedScrim = false; }}>
  <div class="panel" role="dialog" aria-modal="true" aria-label={$t('settings.title')} tabindex="-1" bind:this={dialog} onkeydown={trapFocus}>
    <aside class="side">
      <div class="side-top">
        <span class="modal-title">{$t('settings.title')}</span>
        <button type="button" class="close" bind:this={close} aria-label={$t('settings.close')} title={$t('settings.close')} onclick={onClose}>
          <svg viewBox="0 0 12 12" aria-hidden="true"><path d="m3 3 6 6M9 3 3 9" /></svg>
        </button>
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
      <nav class="categories" bind:this={nav} aria-label={$t('windows.settings.categoriesNav')} onkeydown={navigate}>
        {#each settingsSections as section (section)}
          {@const items = matches.filter(category => category.section === section)}
          {#if items.length}
            <div class="section" role="group" aria-labelledby={`settings-section-${section}`}>
              <p class="section-title" id={`settings-section-${section}`}>{$t(settingsSectionKey(section))}</p>
              {#each items as category (category.id)}
                <button type="button" class="item" data-category={category.id} aria-current={selected === category.id ? 'page' : undefined} onclick={() => selectCategory(category.id)}>
                  <span class="glyph"><SettingsIcon name={category.id} /></span>
                  <span class="label">{$t(category.titleKey)}</span>
                </button>
              {/each}
            </div>
          {/if}
        {/each}

        {#if query.trim() && settingMatches.length}
          <div class="section matches-section" role="group" aria-labelledby="settings-search-matches">
            <p class="section-title" id="settings-search-matches">{$t('windows.settings.searchMatches')}</p>
            {#each settingMatches as item (item.id)}
              <button type="button" class="match-item" data-setting-match={item.id} onclick={() => void jumpToSetting(item)}>
                <span class="match-title">{$t(item.titleKey)}</span>
                <span class="match-category">{categoryTitle(item.category)}</span>
              </button>
            {/each}
          </div>
        {/if}

        {#if !matches.length}<p class="empty" role="status">{$t('windows.settings.noResults')}</p>{/if}
      </nav>
    </aside>

    <div class="detail settings-detail" bind:this={detailEl} role="region" aria-labelledby="settings-category-title">
      {#key selected}
        <div class="content" data-category={selected}>
          <header class="pane-header">
            <h2 id="settings-category-title">{$t(current.titleKey)}</h2>
            <p>{$t(current.subtitleKey)}</p>
          </header>
          {#if selected === 'general'}<GeneralSettings />
          {:else if selected === 'playback'}<PlaybackSettings {exponentialVolume} {volumeModePending} {onExponentialVolume} />
          {:else if selected === 'lyrics'}<LyricsSettings />
          {:else if selected === 'appearance'}<AppearanceSettings />
          {:else if selected === 'visualProviders'}
            <div class="stack">
              <SettingsGroup><div class="slot"><VisualProviderSettings /></div></SettingsGroup>
              <SettingsGroup title={$t('lyrics.sources.title')} footer={$t('lyrics.sources.hint')}><LyricsSourcesSettings /></SettingsGroup>
            </div>
          {:else if selected === 'homeFeed'}<HomeFeedSettings {settings} {kind} {categories} {libraryError} {onChange} {onKind} {onRetryLibrary} scrollSelector={detailSelector} />
          {:else if selected === 'account'}<AccountSettings />
          {:else if selected === 'storage'}<StorageSettings />
          {:else}<ShortcutsSettings />{/if}
        </div>
      {/key}
    </div>
  </div>
</div>
<style>
  .scrim {
    position:fixed;
    z-index:120;
    inset:var(--titlebar-height, 32px) 0 0 0;
    display:grid;
    place-items:center;
    box-sizing:border-box;
    padding:12px;
    background:rgb(6 6 9 / 58%);
    backdrop-filter:blur(4px);
  }
  /* Apple: up to 1240x860, never below 780x520, otherwise follows the window. */
  .panel {
    box-sizing:border-box;
    display:grid;
    grid-template-columns:256px minmax(0, 1fr);
    overflow:hidden;
    color:#f5f5f8;
    width:min(clamp(780px, calc(100vw - 48px), 1240px), calc(100vw - 24px));
    height:min(clamp(520px, calc(100vh - 96px), 860px), calc(100vh - var(--titlebar-height, 32px) - 24px));
    background:#17171c;
    border:1px solid rgb(255 255 255 / 10%);
    border-radius:14px;
    box-shadow:0 24px 64px rgb(0 0 0 / 68%), 0 2px 12px rgb(0 0 0 / 40%), inset 0 1px 0 rgb(255 255 255 / 6%);
  }
  .panel:focus { outline:none; }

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
    justify-content:space-between;
    gap:10px;
    padding:16px 14px 8px 16px;
  }
  .modal-title {
    font-size:14px;
    font-weight:650;
    letter-spacing:-0.012em;
    color:#f2f2f6;
  }
  button { border:0; color:inherit; font:inherit; cursor:pointer; }
  .close {
    display:inline-flex;
    align-items:center;
    justify-content:center;
    width:28px;
    height:28px;
    padding:0;
    border-radius:7px;
    background:transparent;
    color:rgb(255 255 255 / 52%);
    transition:background-color 120ms ease, color 120ms ease;
  }
  .close:hover { background:rgb(255 255 255 / 9%); color:#fff; }
  .close:focus-visible { outline:2px solid var(--sideb-highlight, #d06c70); outline-offset:-2px; }
  .close svg { width:11px; height:11px; }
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
  .search input::placeholder { color:rgb(255 255 255 / 40%); }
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
    color:rgb(255 255 255 / 40%);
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
  .categories::-webkit-scrollbar,
  .detail::-webkit-scrollbar { width:6px; }
  .categories::-webkit-scrollbar-track,
  .detail::-webkit-scrollbar-track { background:transparent; }
  .categories::-webkit-scrollbar-thumb,
  .detail::-webkit-scrollbar-thumb { background:rgb(255 255 255 / 14%); border-radius:999px; }
  .categories::-webkit-scrollbar-thumb:hover,
  .detail::-webkit-scrollbar-thumb:hover { background:rgb(255 255 255 / 24%); }
  .section { display:flex; flex-direction:column; gap:2px; }
  .section-title {
    margin:0;
    padding:0 10px 4px;
    font-size:10.5px;
    font-weight:600;
    line-height:14px;
    letter-spacing:0.06em;
    text-transform:uppercase;
    color:rgb(255 255 255 / 38%);
  }
  .item {
    position:relative;
    display:flex;
    align-items:center;
    gap:10px;
    box-sizing:border-box;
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
  .item[aria-current='page'] {
    background:rgb(255 255 255 / 9%);
    color:#ffffff;
    font-weight:550;
  }
  .item[aria-current='page']::before {
    content:'';
    position:absolute;
    left:0;
    top:7px;
    bottom:7px;
    width:3px;
    border-radius:0 3px 3px 0;
    background:var(--sideb-highlight, #d06c70);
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

  .matches-section {
    padding-top:12px;
    border-top:1px solid rgb(255 255 255 / 7%);
  }
  .match-item {
    display:flex;
    flex-direction:column;
    gap:1px;
    width:100%;
    padding:7px 10px;
    border-radius:8px;
    background:transparent;
    text-align:left;
    transition:background-color 120ms ease;
  }
  .match-item:hover { background:rgb(255 255 255 / 6%); }
  .match-item:focus-visible { outline:2px solid var(--sideb-highlight, #d06c70); outline-offset:-2px; }
  .match-title {
    font-size:12.5px;
    font-weight:500;
    color:#f2f2f6;
    overflow:hidden;
    text-overflow:ellipsis;
    white-space:nowrap;
  }
  .match-category {
    font-size:11px;
    color:rgb(255 255 255 / 44%);
  }

  .empty { margin:4px 0 0; padding:0 10px; font-size:12px; color:rgb(255 255 255 / 48%); }

  .detail {
    min-width:0;
    min-height:0;
    overflow-y:auto;
    background:#18181d;
    container-type:inline-size;
    container-name:settings-detail;
  }
  .content {
    box-sizing:border-box;
    display:flex;
    flex-direction:column;
    gap:24px;
    width:100%;
    max-width:740px;
    margin-inline:auto;
    padding:28px 36px 36px;
  }
  .content[data-category='homeFeed'] { max-width:980px; }
  .pane-header {
    display:flex;
    flex-direction:column;
    gap:4px;
    padding-bottom:18px;
    border-bottom:1px solid rgb(255 255 255 / 7%);
  }
  h2 {
    margin:0;
    font-size:24px;
    line-height:30px;
    font-weight:650;
    letter-spacing:-0.02em;
    color:#f8f8fb;
  }
  .pane-header p {
    margin:0;
    font-size:13px;
    line-height:18px;
    color:rgb(255 255 255 / 54%);
  }
  .stack { display:flex; flex-direction:column; gap:22px; min-width:0; }
  .slot { display:flex; flex-direction:column; gap:6px; min-width:0; font-size:13px; }
  @media (prefers-reduced-transparency:reduce) { .scrim { backdrop-filter:none; } }
</style>
