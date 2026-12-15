<script lang="ts">
  import { onMount } from 'svelte';
  import { t } from '$lib/i18n';
  import { createVisualProviderSettings, settingsStatusKey } from '$lib/visualProvider';
  import ControlButton from '../common/ControlButton.svelte';
  import SettingsSwitch from './SettingsSwitch.svelte';
  import VisualProviderLoginDialog from './VisualProviderLoginDialog.svelte';

  // Self-contained section (no props): HomeSettings supplies the surrounding group and heading.
  // The generic provider contract only: the executable owns every Spotify detail.
  const settings = createVisualProviderSettings();
  const id = $props.id();
  const view = $derived($settings);
  const current = $derived(view.state);
  const provider = $derived(current?.provider ?? null);
  let token = $state('');
  let folder = $state('');
  let showManualToken = $state(false);
  let showFolder = $state(false);

  onMount(() => {
    const stop = settings.start();
    return () => { token = ''; stop(); };
  });

  async function saveToken() {
    const value = token;
    token = ''; // never keep a typed secret in the view
    await settings.saveToken(value);
  }
  async function installFolder() {
    if (await settings.installFromFolder(folder)) { folder = ''; showFolder = false; }
  }
  const signIn = () => settings.signIn(provider?.name ? $t('visualProvider.loginSheetTitle', [provider.name]) : null);
</script>

<div class="provider" data-setting-id="visual-providers">
  <p class="hint">{$t('visualProvider.hint')}</p>

  {#if current?.installed && provider}
    <div class="row name">
      <div class="provider-meta">
        <strong>{provider.name}</strong>
        <span class="version-pill">v{provider.version}</span>
      </div>
      <span class="status" role="status" data-status={current.statusKey}>{$t(settingsStatusKey(current.statusKey))}</span>
    </div>

    <div class="row switch">
      <span class="row-label" id={`${id}-enable`}>{$t('visualProvider.enable')}</span>
      <SettingsSwitch checked={current.enabled} labelledby={`${id}-enable`} disabled={!current.hasCredential || view.pending}
        onChange={settings.setEnabled} />
    </div>

    {#if provider.webLogin}
      <div class="row account">
        {#if current.hasCredential}
          <span class="connected">
            <svg viewBox="0 0 16 16" aria-hidden="true"><circle cx="8" cy="8" r="6.5" /><path d="m5.2 8.2 2 2 3.6-4" /></svg>
            {$t('visualProvider.accountConnected')}
          </span>
          <ControlButton size="utility" disabled={view.pending} onclick={signIn}>{$t('visualProvider.reconnect')}</ControlButton>
        {:else}
          <span class="muted">{$t('visualProvider.signIn')}</span>
          <ControlButton size="utility" emphasis="prominent" disabled={view.pending} onclick={signIn}>{$t('visualProvider.signIn')}</ControlButton>
        {/if}
      </div>
    {/if}

    {#snippet tokenEntry()}
      <div class="entry">
        <label for={`${id}-token`}>{$t('visualProvider.token')}</label>
        <div class="inline-input">
          <input id={`${id}-token`} type="password" autocomplete="off" spellcheck="false" bind:value={token} />
          <ControlButton size="utility" disabled={!token.trim() || view.pending} onclick={saveToken}>{$t('windows.visualProvider.saveToken')}</ControlButton>
        </div>
        <p>{$t('windows.visualProvider.tokenHint')}</p>
      </div>
    {/snippet}
    <div class="row manual">
      {#if provider.webLogin}
        <details bind:open={showManualToken}>
          <summary>{$t('visualProvider.manualToken')}</summary>
          {@render tokenEntry()}
        </details>
      {:else}
        {@render tokenEntry()}
      {/if}
    </div>

    <div class="row footer">
      <span class="muted">{provider.name}</span>
      <ControlButton size="utility" disabled={view.pending} onclick={() => settings.uninstall()}>{$t('visualProvider.remove')}</ControlButton>
    </div>
  {:else if current}
    <div class="row empty">
      <span>{$t('windows.visualProvider.notInstalled')}</span>
      {#if current.bundledAvailable}
        <ControlButton size="utility" emphasis="prominent" disabled={view.pending} onclick={() => settings.installBundled()}>{$t('windows.visualProvider.installBundled')}</ControlButton>
      {/if}
    </div>
  {/if}

  {#if current}
    <div class="row install">
      <details bind:open={showFolder}>
        <summary>{$t('visualProvider.install')}</summary>
        <div class="entry">
          <label for={`${id}-folder`}>{$t('windows.visualProvider.folderLabel')}</label>
          <div class="inline-input">
            <input id={`${id}-folder`} type="text" autocomplete="off" spellcheck="false" placeholder="C:\Proveedores\spotify-canvas" bind:value={folder} />
            <ControlButton size="utility" disabled={!folder.trim() || view.pending} onclick={installFolder}>{$t('windows.visualProvider.folderInstall')}</ControlButton>
          </div>
        </div>
      </details>
    </div>
  {/if}

  {#if view.failed}<p class="error" role="alert">{$t('windows.visualProvider.error')}</p>{/if}
</div>

{#if view.login}
  <VisualProviderLoginDialog providerName={provider?.name ?? ''} progress={view.login} onClose={() => settings.closeLogin()} />
{/if}

<style>
  .provider { display:flex; flex-direction:column; gap:12px; min-width:0; font-size:13px; color:#f4f4f7; }
  .hint { margin:0; font-size:12px; line-height:17px; color:rgb(255 255 255 / 54%); }
  .row { display:flex; align-items:center; justify-content:space-between; gap:14px; min-width:0; }
  .row + .row { padding-top:12px; border-top:1px solid rgb(255 255 255 / 6%); }
  .row-label { font-size:13.5px; font-weight:500; }
  .provider-meta { display:inline-flex; align-items:center; gap:8px; min-width:0; }
  .provider-meta strong { font-size:14px; font-weight:600; overflow-wrap:anywhere; }
  .version-pill { padding:2px 7px; border-radius:999px; background:rgb(255 255 255 / 7%); border:1px solid rgb(255 255 255 / 9%); font-size:11px; color:rgb(255 255 255 / 66%); font-variant-numeric:tabular-nums; }
  .connected { display:inline-flex; align-items:center; gap:6px; font-weight:500; color:#9de8b8; }
  .connected svg { width:15px; height:15px; fill:none; stroke:#7fe3a2; stroke-width:1.6; stroke-linecap:round; stroke-linejoin:round; }
  .muted { font-size:12.5px; color:rgb(255 255 255 / 54%); }
  .manual, .install { display:block; }
  details summary { cursor:pointer; font-size:12px; font-weight:500; color:rgb(255 255 255 / 68%); }
  details summary:hover { color:#fff; }
  details summary:focus-visible { outline:2px solid var(--sideb-highlight,#d06c70); outline-offset:2px; border-radius:4px; }
  .entry { display:flex; flex-direction:column; align-items:stretch; gap:8px; padding-top:10px; }
  .entry label { font-size:12px; color:rgb(255 255 255 / 62%); }
  .inline-input { display:flex; align-items:center; gap:8px; min-width:0; }
  .entry input { flex:1; min-width:0; box-sizing:border-box; height:32px; padding:0 11px; border:1px solid rgb(255 255 255 / 12%); border-radius:8px; background:#141418; color:#f4f4f7; font:inherit; font-size:12.5px; }
  .entry input:focus-visible { outline:2px solid var(--sideb-highlight,#d06c70); outline-offset:1px; }
  .entry p { margin:0; font-size:11.5px; line-height:16px; color:rgb(255 255 255 / 50%); }
  .status { padding:3px 9px; border-radius:999px; background:rgb(255 255 255 / 6%); border:1px solid rgb(255 255 255 / 8%); font-size:11.5px; line-height:15px; color:rgb(255 255 255 / 70%); }
  .error { margin:0; font-size:12px; color:#ffb9c0; }
  .empty span { color:rgb(255 255 255 / 58%); }
</style>
