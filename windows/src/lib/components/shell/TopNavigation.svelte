<script lang="ts">
  import { liquidGlass } from '$lib/glass/liquidGlass';
  import { t } from '$lib/i18n';
  import { selectionSide } from '$lib/motion/spring';
  import type { AuthStatusDto } from '$lib/types';
  import SidebarIcon from '../sidebar/SidebarIcon.svelte';
  import AccountPopover, { type AccountShortcut } from './AccountPopover.svelte';

  type Destination = 'home' | 'explore' | 'library';
  /** Same value the sidebar receives; only home/explore/library mark a destination as selected. */
  interface Props {
    activeDestination: string;
    /** Player fullscreen: destinations/search/history/account hide and only a compact reopen control stays. */
    compact?: boolean;
    inert?: boolean;
    searchOpen?: boolean;
    canBack?: boolean;
    canForward?: boolean;
    auth: AuthStatusDto;
    onReopen: () => void;
    onHome: () => void;
    onExplore: () => void;
    onLibrary: () => void;
    onSearch: () => void;
    onBack?: () => void;
    onForward?: () => void;
    onLogin: () => void;
    onCancelLogin: () => void;
    onLogout: () => void;
    onCheckUpdates?: () => void;
    onSettings?: () => void;
    onLikes?: () => void;
    onHistory?: () => void;
    onCreatePlaylist?: () => void;
  }
  let { activeDestination, compact = false, inert = false, searchOpen = false, canBack = false, canForward = false, auth, onReopen, onHome, onExplore, onLibrary, onSearch,
    onBack, onForward, onLogin, onCancelLogin, onLogout, onCheckUpdates, onSettings, onLikes, onHistory, onCreatePlaylist }: Props = $props();

  let accountOpen = $state(false);
  let brokenAvatar = $state<string | null>(null);
  let accountButton = $state<HTMLButtonElement>();
  /** Same order as the sidebar it replaces (NAV-06). */
  const destinations: { id: Destination; label: string; run: () => void }[] = $derived([
    { id: 'home', label: $t('sidebar.home'), run: onHome },
    { id: 'library', label: $t('sidebar.library'), run: onLibrary },
    { id: 'explore', label: $t('sidebar.explore'), run: onExplore },
  ]);
  /** Side the selection moves to: its front edge leads when it slides (`styles/motion.css`). */
  const towards = selectionSide();
  const toward = $derived(towards(destinations.findIndex(item => item.id === activeDestination)));
  const shortcuts: AccountShortcut[] = $derived([
    { id: 'likes', icon: 'heart', label: $t('sidebar.liked'), onSelect: () => onLikes?.() },
    { id: 'history', icon: 'history', label: $t('sidebar.history'), onSelect: () => onHistory?.() },
    { id: 'create', icon: 'plus', label: $t('windows.ui.createPlaylist'), disabled: auth.state !== 'ready' || !onCreatePlaylist, onSelect: () => onCreatePlaylist?.() },
  ]);
  $effect(() => { if (compact || inert || searchOpen) accountOpen = false; });
  function closeAccount(restoreFocus: boolean) {
    accountOpen = false;
    if (restoreFocus) queueMicrotask(() => accountButton?.focus());
  }
</script>

<nav class="topnav" class:compact aria-label={$t('windows.ui.topNavigation')} {inert}>
  <div class="side start">
  <button use:liquidGlass={compact ? null : 'capsule'} data-floating={compact ? undefined : ''} type="button" class="reopen" data-topnav-reopen aria-label={$t('windows.ui.expandSidebar')} title={$t('windows.ui.expandSidebar')} aria-pressed="false" onclick={onReopen}>
    <svg viewBox="0 0 24 24" aria-hidden="true"><rect x="3" y="4" width="18" height="16" rx="2"/><path d="M9 4v16"/></svg>
  </button>
  {#if !compact}
    <button use:liquidGlass={'capsule'} data-floating type="button" class="glass search" class:away={searchOpen} data-topnav-search aria-label={$t('sidebar.search')} title={$t('windows.ui.searchSideB')} inert={searchOpen} onclick={onSearch}>
      <SidebarIcon name="search" />
    </button>
  {/if}
  </div>
  {#if !compact}
    <div class="center"><div use:liquidGlass={'capsule'} data-floating class="glass destinations" class:away={searchOpen} data-toward={toward} role="group" aria-label={$t('navigation.main')} inert={searchOpen}>
      {#each destinations as destination (destination.id)}
        <button type="button" class="destination" class:selected={activeDestination === destination.id} aria-current={activeDestination === destination.id ? 'page' : undefined} aria-label={destination.label} title={destination.label} onclick={destination.run}>
          <SidebarIcon name={destination.id} /><span class="name">{destination.label}</span>
        </button>
      {/each}
    </div></div>
    <div class="side end">
    <div use:liquidGlass={'capsule'} data-floating class="glass history" role="group" aria-label={$t('windows.ui.navigationHistory')}>
      <button type="button" aria-label={$t('navigation.back')} title={$t('navigation.back')} disabled={!canBack} onclick={onBack}><svg viewBox="0 0 24 24" aria-hidden="true"><path d="m15 18-6-6 6-6"/></svg></button>
      <span class="divider" aria-hidden="true"></span>
      <button type="button" aria-label={$t('navigation.forward')} title={$t('navigation.forward')} disabled={!canForward} onclick={onForward}><svg viewBox="0 0 24 24" aria-hidden="true"><path d="m9 18 6-6-6-6"/></svg></button>
    </div>
    <button bind:this={accountButton} use:liquidGlass={'capsule'} data-floating type="button" class="glass account" aria-label={$t('windows.ui.openAccountOptions')} title={auth.state === 'ready' ? (auth.name ?? $t('windows.ui.yourAccount')) : $t('account.sign_in')} aria-haspopup="dialog" aria-expanded={accountOpen} aria-controls="account-popover" onclick={() => accountOpen = !accountOpen}>
      {#if auth.state === 'ready' && auth.thumbnail && brokenAvatar !== auth.thumbnail}<img src={auth.thumbnail} alt="" onerror={() => brokenAvatar = auth.thumbnail} />{:else}<SidebarIcon name="profile" />{/if}
    </button>
    </div>
    {#if accountOpen}
      <AccountPopover {auth} anchor={accountButton} onClose={closeAccount} {onLogout} {onLogin} {onCancelLogin} {onCheckUpdates} {onSettings} {shortcuts} />
    {/if}
  {/if}
</nav>

<style>
  .topnav {
    /* One row over the page, clear of the 32px window buttons and aligned with the page on both sides. It spans the content:
       the whole window, or up to the playback sidebar when it is open. */
    position: fixed; z-index: 201; top: 0; left: 0; right: var(--playback-reserve, 0px); height: var(--titlebar-height, 88px); box-sizing: border-box;
    /* Both sides keep the same width (128px is the wider one, history + account), so the destinations are always on the centre
       and they are the only ones that give way in a cramped strip. */
    display: grid; grid-template-columns: minmax(128px, 1fr) minmax(0, 366px) minmax(128px, 1fr); align-items: center; column-gap: 10px;
    padding: var(--topnav-top, 38px) var(--topnav-inset, 32px) 8px;
    color: #fff; font: 13px/1.3 var(--sideb-font-family); pointer-events: none;
  }
  .topnav > :global(*) { pointer-events: auto; }
  /* Search at the start, history and account at the end; the gaps stay free to drag the window. */
  .topnav > .side { display: flex; align-items: center; gap: 10px; min-width: 0; pointer-events: none; }
  .side > :global(*) { pointer-events: auto; }
  .side.end { justify-content: flex-end; }
  .topnav.compact { display: flex; right: auto; width: 40px; height: 32px; padding: 0 0 0 4px; }
  button { padding: 0; border: 0; color: inherit; background: transparent; font: inherit; cursor: pointer; }
  button:focus-visible { outline: 2px solid var(--sideb-highlight, #d06c70); outline-offset: -3px; }
  button:disabled { opacity: .35; cursor: default; }
  svg { width: 18px; height: 18px; fill: none; stroke: currentColor; stroke-width: 1.8; stroke-linecap: round; stroke-linejoin: round; }
  .topnav :global(svg) { width: 18px; height: 18px; }
  .glass, .reopen {
    box-sizing: border-box; flex: none; display: flex; align-items: center; justify-content: center; height: 42px; border-radius: 21px;
    border: 1px solid var(--sideb-surface-border, rgb(255 255 255 / 8%)); color: #fff;
    background: var(--sideb-acrylic-surface, rgb(43 43 49 / 62%)); backdrop-filter: var(--sideb-acrylic-blur);
    box-shadow: 0 0 0 1px rgb(0 0 0 / 14%), 0 4px 14px rgb(0 0 0 / 22%), inset 0 1px 0 rgb(255 255 255 / 7%);
  }
  .reopen { width: 42px; }
  .compact .reopen { width: 32px; height: 32px; border: 0; border-radius: 5px; background: transparent; backdrop-filter: none; box-shadow: none; color: #dedee2; }
  .compact .reopen:hover { background: rgb(255 255 255 / 10%); }
  .reopen:hover, .search:hover, .account:hover { background-color: color-mix(in srgb, var(--sideb-acrylic-surface, rgb(43 43 49 / 62%)), white 9%); }
  .compact .reopen:hover { background-color: rgb(255 255 255 / 10%); }
  .search, .account { width: 42px; padding: 0; overflow: hidden; }
  .account img { width: 32px; height: 32px; border-radius: 50%; object-fit: cover; }
  .away { visibility: hidden; }
  .center { container: topnav-center / inline-size; min-width: 0; }
  .destinations { width: 100%; max-width: 246px; margin-inline: auto; padding: 0 2px; gap: 0; }
  .destination { flex: 1 1 0; min-width: 0; height: 36px; display: flex; align-items: center; justify-content: center; gap: 8px; border-radius: 18px; font-size: 13.5px; font-weight: 600; white-space: nowrap; }
  .name { display: none; }
  /* Icon and name while the three fit; in a cramped strip the names go and the tooltip stays. */
  @container topnav-center (min-width: 340px) { .destinations { max-width: none; } .destination { flex: 1 1 auto; padding-inline: 12px; } .name { display: inline; } }
  .destination:hover { background: rgb(255 255 255 / 7%); }
  .destination.selected, .destination.selected:hover { color: var(--sideb-highlight, #d06c70); background: rgb(255 255 255 / 12%); box-shadow: inset 0 0 0 1px rgb(255 255 255 / 10%); }
  /* On glass the accent red would sit on the red or orange of a cover: the pill marks the place and the text stays white. */
  .glass:global([data-liquid-glass]) .destination.selected { color: #fff; box-shadow: none; } /* a second ring next to the rim reads as a thick white outline */
  .history { width: 76px; padding: 0 2px; }
  .history button { flex: 1 1 0; height: 36px; display: grid; place-items: center; min-width: 0; border-radius: 18px; }
  .history button:hover:not(:disabled) { background: rgb(255 255 255 / 9%); }
  .divider { flex: none; width: 1px; height: 16px; background: rgb(255 255 255 / 18%); }
  @media (prefers-reduced-transparency: reduce) {
    .glass, .reopen { background: var(--sideb-acrylic-fallback, #353538); backdrop-filter: none; }
    .compact .reopen { background: transparent; }
  }
  @media (forced-colors: active) {
    .glass, .reopen { background: Canvas; color: CanvasText; border-color: CanvasText; box-shadow: none; backdrop-filter: none; }
    .destination.selected { background: Highlight; color: HighlightText; box-shadow: none; }
    .compact .reopen { border: 0; }
  }
  @media (prefers-reduced-motion: no-preference) {
    .destination, .history button, .reopen, .search, .account { transition: background-color 120ms ease; }
  }
</style>
