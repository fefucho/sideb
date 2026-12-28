<script lang="ts" module>
  import type { MenuIconName } from '$lib/menu/types';
  export interface AccountShortcut { id: string; label: string; icon?: MenuIconName; disabled?: boolean; onSelect: () => void }
</script>

<script lang="ts">
  import { t } from '$lib/i18n';
  import { onMount, tick } from 'svelte';
  import type { AuthStatusDto } from '$lib/types';
  import { liquidGlass } from '$lib/glass/liquidGlass';
  import { interfaceZoom } from '$lib/appearance/zoom';
  import MenuIcon from '../menu/MenuIcon.svelte';

  /** Signed-in account menu shared by the sidebar profile and the top navigation. The host owns the open state; this component owns Escape, outside click and resize while mounted. */
  interface Props {
    auth: AuthStatusDto;
    anchor: HTMLElement | undefined;
    onClose: (restoreFocus: boolean) => void;
    onLogout: () => void;
    onLogin?: () => void;
    onCancelLogin?: () => void;
    onCheckUpdates?: () => void;
    onSettings?: () => void;
    shortcuts?: AccountShortcut[];
    /** Changing this value repositions the menu (for example when the sidebar collapses). */
    layoutKey?: unknown;
  }
  let { auth, anchor, onClose, onLogout, onLogin, onCancelLogin, onCheckUpdates, onSettings, shortcuts = [], layoutKey }: Props = $props();
  let popover = $state<HTMLDivElement>();
  let position = $state({ left: 12, top: 12 });
  let broken = $state<string | null>(null);

  function place() {
    const rect = anchor?.getBoundingClientRect();
    if (!rect || !popover) return;
    const margin = 12;
    const viewportWidth = window.innerWidth;
    const viewportHeight = window.innerHeight;
    const box = popover.getBoundingClientRect();
    // Under a button at the right end it lines up with its right edge instead of running out of the window.
    const left = Math.max(margin, rect.left + box.width + margin > viewportWidth ? rect.right - box.width : rect.left);
    const above = rect.top - box.height - 8;
    const below = rect.bottom + 8;
    const top = above >= margin ? above : Math.min(below, viewportHeight - box.height - margin);
    const zoom = interfaceZoom(popover);
    position = { left: left / zoom, top: Math.max(margin, top) / zoom };
  }

  onMount(() => {
    place();
    popover?.querySelector<HTMLButtonElement>('button')?.focus();
  });
  $effect(() => { layoutKey; void tick().then(place); });

  function keydown(event: KeyboardEvent) {
    if (event.key === 'Escape') { event.preventDefault(); onClose(true); }
  }
  function click(event: MouseEvent) {
    const target = event.target;
    if (target instanceof Node && !popover?.contains(target) && !anchor?.contains(target)) onClose(false);
  }
</script>

<svelte:window onkeydown={keydown} onclick={click} onresize={place} />

<div use:liquidGlass={'sheet'} bind:this={popover} id="account-popover" class="account-popover" style:left={`${position.left}px`} style:top={`${position.top}px`} role="dialog" aria-label={$t('menu.account')} aria-modal="false">
  <div class="popover-account">
    {#if auth.state === 'ready' && auth.thumbnail && broken !== auth.thumbnail}<img class="popover-avatar" src={auth.thumbnail} alt="" onerror={() => broken = auth.thumbnail} />{:else}<span class="popover-avatar fallback"><MenuIcon name="person" /></span>{/if}
    {#if auth.state === 'ready'}<span><strong>{auth.name ?? $t('windows.ui.yourAccount')}</strong><small>{auth.email || auth.handle || $t('account.active_session')}</small></span>
    {:else}<span><strong>{$t('account.guest_mode')}</strong><small>{auth.state === 'authorizing' ? $t('windows.ui.openingSignInCancel') : $t('account.sign_in')}</small></span>{/if}
  </div>
  <div class="rule"></div>
  {#each shortcuts as shortcut (shortcut.id)}{@render option(shortcut.icon, shortcut.label, shortcut.onSelect, shortcut.disabled)}{/each}
  {#if onSettings}{@render option('settings', $t('settings.title'), onSettings)}{/if}
  {#if onCheckUpdates}{@render option('refresh', $t('menu.check_updates'), onCheckUpdates)}{/if}
  <div class="rule"></div>
  {#if auth.state === 'ready'}{@render option('sign-out', $t('account.sign_out'), onLogout, false, 'signout')}
  {:else if auth.state === 'authorizing'}{@render option(undefined, $t('windows.ui.cancelSignIn'), () => onCancelLogin?.())}
  {:else}{@render option('person', $t('account.sign_in'), () => onLogin?.())}{/if}
</div>

{#snippet option(icon: MenuIconName | undefined, label: string, run: () => void, disabled = false, name = '')}
  <button type="button" class={`option ${name}`} {disabled} onclick={() => { onClose(false); run(); }}><MenuIcon name={icon} /><span>{label}</span></button>
{/snippet}

<style>
  /* Same surface and rows as the «…» menus (NAV-04). */
  .account-popover { position: fixed; z-index: 220; box-sizing: border-box; width: min(252px, calc(100vw - 24px)); max-height: calc(100vh - 24px); overflow-y: auto; padding: 5px; border: 1px solid rgb(255 255 255 / 12%); border-radius: 12px; background: #29292f; color: #f3f1f2; font: 13px/1.35 var(--sideb-font-family); box-shadow: 0 10px 30px rgb(0 0 0 / 45%); }
  .popover-account { display: flex; align-items: center; gap: 10px; padding: 8px 9px 9px; }
  .popover-account > span:last-child { display: flex; flex-direction: column; gap: 2px; min-width: 0; }
  .popover-account strong, .popover-account small { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .popover-account strong { font-size: 14px; font-weight: 600; }
  .popover-account small { color: rgb(255 255 255 / 70%); font-size: 12px; }
  .popover-avatar { flex: none; width: 38px; height: 38px; border-radius: 50%; object-fit: cover; }
  .popover-avatar.fallback { display: grid; place-items: center; background: rgb(255 255 255 / 12%); }
  .rule { height: 1px; margin: 4px 6px; background: rgb(255 255 255 / 10%); }
  .option { display: flex; align-items: center; gap: 10px; width: 100%; min-height: 34px; padding: 6px 9px; border: 0; border-radius: 6px; background: transparent; color: inherit; font: inherit; text-align: left; cursor: pointer; }
  .option span { min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .option:hover:not(:disabled) { background: rgb(255 255 255 / 9%); }
  .option:disabled { opacity: .4; cursor: default; }
  .option:focus-visible { outline: 2px solid var(--sideb-highlight, #d06c70); outline-offset: -2px; }
</style>
