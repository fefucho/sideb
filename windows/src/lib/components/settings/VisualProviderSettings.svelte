<script lang="ts">
  import { onMount } from 'svelte';
  import { t } from '$lib/i18n';
  import { settingsDialogHost } from '$lib/settings/dialogHost';
  import { createVisualProviderSettings } from '$lib/visualProvider';
  import ControlButton from '../common/ControlButton.svelte';
  import DialogFrame from '../common/DialogFrame.svelte';
  import SettingsGroup from './SettingsGroup.svelte';
  import SettingsRow from './SettingsRow.svelte';
  import SettingsSwitch from './SettingsSwitch.svelte';
  import VisualProviderLoginDialog from './VisualProviderLoginDialog.svelte';

  // Self-contained section (no props). The generic provider contract only: the executable owns every Spotify detail.
  const settings = createVisualProviderSettings();
  const id = $props.id();
  const view = $derived($settings);
  const current = $derived(view.state);
  const provider = $derived(current?.installed ? current.provider : null);
  let token = $state('');
  let folder = $state('');
  let advanced = $state(false);
  let confirming = $state(false);

  const needsSignIn = $derived(!!current && (!current.hasCredential || current.authBlocked));
  const status = $derived(needsSignIn ? 'windows.visualProvider.needsSignIn' : current?.enabled ? 'windows.visualProvider.active' : 'windows.visualProvider.inactive');
  /** The last lookup is about the song on screen, not about this configuration: it gets its own quiet line (CFG-12). */
  const SONG_NOTES: Record<string, string> = {
    'visualProvider.status.absent': 'windows.visualProvider.songMissing',
    'visualProvider.status.unresolved': 'windows.visualProvider.songMissing',
    'visualProvider.status.rateLimited': 'windows.visualProvider.songWaiting',
    'visualProvider.status.unavailable': 'windows.visualProvider.songUnavailable',
    'visualProvider.status.unsupported': 'visualProvider.status.unsupported',
  };
  const songNote = $derived(current?.enabled && !needsSignIn ? SONG_NOTES[current.statusKey] : undefined);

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
    if (await settings.installFromFolder(folder)) folder = '';
  }
  async function uninstall() {
    if (await settings.uninstall()) advanced = false;
    confirming = false;
  }
  const signIn = () => settings.signIn(provider?.name ? $t('visualProvider.loginSheetTitle', [provider.name]) : null);
</script>

{#snippet tokenEntry()}
  <div class="entry">
    <label for={`${id}-token`}>{$t('visualProvider.token')}</label>
    <div class="inline-input">
      <input id={`${id}-token`} type="password" autocomplete="off" spellcheck="false" aria-describedby={`${id}-token-hint`} bind:value={token} />
      <ControlButton size="utility" disabled={!token.trim() || view.pending} onclick={saveToken}>{$t('windows.visualProvider.saveToken')}</ControlButton>
    </div>
    <p id={`${id}-token-hint`}>{$t('windows.visualProvider.tokenHint')}</p>
  </div>
{/snippet}

<div class="provider">
  {#if current}
    <SettingsGroup settingId="visual-providers" title={provider?.name ?? $t('windows.visualProvider.group')}>
      {#if provider}
        <SettingsRow title={$t('windows.visualProvider.use')} subtitle={$t('windows.visualProvider.use.hint')}>
          {#snippet meta()}{#if songNote}<span class="song-note">{$t(songNote)}</span>{/if}{/snippet}
          {#snippet children({ labelId, hintId })}
            <span class="status" class:warn={needsSignIn} role="status">{$t(status)}</span>
            <SettingsSwitch id="visual-provider-toggle" checked={current.enabled} labelledby={labelId} describedby={hintId} disabled={!current.hasCredential || view.pending} onChange={settings.setEnabled} />
          {/snippet}
        </SettingsRow>
        {#if provider.webLogin}
          <SettingsRow title={$t('windows.visualProvider.account')}>
            {#snippet meta()}
              {#if needsSignIn}<span class="muted">{$t('windows.visualProvider.disconnected')}</span>
              {:else}<span class="connected"><svg viewBox="0 0 16 16" aria-hidden="true"><circle cx="8" cy="8" r="6.5" /><path d="m5.2 8.2 2 2 3.6-4" /></svg>{$t('windows.visualProvider.connected')}</span>{/if}
            {/snippet}
            {#snippet children()}
              {#if needsSignIn}<ControlButton size="utility" emphasis="prominent" disabled={view.pending} onclick={signIn}>{$t('windows.visualProvider.signIn')}</ControlButton>
              {:else}<ControlButton size="utility" disabled={view.pending} onclick={signIn}>{$t('windows.visualProvider.reconnect')}</ControlButton>{/if}
            {/snippet}
          </SettingsRow>
        {:else}
          {@render tokenEntry()}
        {/if}
        <SettingsRow title={$t('windows.visualProvider.uninstallTitle', [provider.name])} subtitle={$t('windows.visualProvider.uninstallHint')}>
          {#snippet children()}
            <ControlButton id="visual-provider-uninstall" size="utility" class="settings-danger" disabled={view.pending} onclick={() => { confirming = true; }}>{$t('windows.visualProvider.uninstall')}</ControlButton>
          {/snippet}
        </SettingsRow>
      {:else}
        <SettingsRow title={$t('windows.visualProvider.use')} subtitle={$t('windows.visualProvider.notInstalled')}>
          {#snippet children()}
            {#if current.bundledAvailable}<ControlButton size="utility" emphasis="prominent" disabled={view.pending} onclick={() => settings.installBundled()}>{$t('windows.visualProvider.installBundled')}</ControlButton>{/if}
          {/snippet}
        </SettingsRow>
      {/if}
      <div class="advanced" data-flush>
        <button type="button" class="disclosure" aria-expanded={advanced} aria-controls={`${id}-advanced`} onclick={() => { advanced = !advanced; }}>
          <span class="disclosure-text">
            <span class="disclosure-title">{$t('windows.visualProvider.advanced')}</span>
            <span class="muted">{$t(provider?.webLogin ? 'windows.visualProvider.advanced.hint' : 'windows.visualProvider.advancedInstall.hint')}</span>
          </span>
          <svg viewBox="0 0 12 12" aria-hidden="true"><path d="M2.5 4.5 6 8l3.5-3.5" /></svg>
        </button>
        <div class="advanced-body" id={`${id}-advanced`} hidden={!advanced}>
          {#if provider?.webLogin}{@render tokenEntry()}{/if}
          <div class="entry">
            <label for={`${id}-folder`}>{$t('windows.visualProvider.folderLabel')}</label>
            <div class="inline-input">
              <input id={`${id}-folder`} type="text" autocomplete="off" spellcheck="false" placeholder="C:\Proveedores\spotify-canvas" aria-describedby={`${id}-folder-hint`} bind:value={folder} />
              <ControlButton size="utility" disabled={!folder.trim() || view.pending} onclick={installFolder}>{$t('windows.visualProvider.folderInstall')}</ControlButton>
            </div>
            <p id={`${id}-folder-hint`}>{$t('windows.visualProvider.folderHint')}</p>
          </div>
        </div>
      </div>
    </SettingsGroup>
  {/if}
  {#if view.failed}<p class="error" role="alert">{$t('windows.visualProvider.error')}</p>{/if}
</div>

{#if confirming && provider}
  <div class="dialog-host" use:settingsDialogHost>
    <DialogFrame role="alertdialog" title={$t('windows.visualProvider.uninstallQuestion', [provider.name])} describedBy={`${id}-uninstall`} busy={view.pending} onClose={() => { confirming = false; }}>
      <p class="confirm-text" id={`${id}-uninstall`}>{$t('windows.visualProvider.uninstallBody', [provider.name])}</p>
      {#snippet footer()}
        <ControlButton data-autofocus disabled={view.pending} onclick={() => { confirming = false; }}>{$t('common.cancel')}</ControlButton>
        <ControlButton emphasis="prominent" loading={view.pending} onclick={uninstall}>{$t('windows.visualProvider.uninstall')}</ControlButton>
      {/snippet}
    </DialogFrame>
  </div>
{/if}
{#if view.login}
  <div class="dialog-host" use:settingsDialogHost>
    <VisualProviderLoginDialog providerName={provider?.name ?? ''} progress={view.login} onClose={() => settings.closeLogin()} />
  </div>
{/if}

<style>
  .provider { display:flex; flex-direction:column; gap:10px; min-width:0; }
  .status { font-size:12.5px; font-weight:500; color:rgb(255 255 255 / 62%); white-space:nowrap; }
  .status.warn { color:#f2b66b; }
  .song-note, .muted { font-size:12px; line-height:17px; color:rgb(255 255 255 / 56%); }
  .song-note { margin-top:3px; color:rgb(255 255 255 / 70%); }
  .connected { display:inline-flex; align-items:center; gap:5px; font-size:12px; line-height:17px; color:#9de8b8; }
  .connected svg { width:14px; height:14px; stroke:#7fe3a2; }
  svg { fill:none; stroke:currentColor; stroke-width:1.5; stroke-linecap:round; stroke-linejoin:round; }
  .disclosure { display:flex; align-items:center; justify-content:space-between; gap:18px; box-sizing:border-box; width:100%; min-height:56px; padding:8px 20px 8px 16px; border:0; background:transparent; color:#f4f4f7; font:inherit; text-align:left; cursor:pointer; }
  .disclosure:hover { background:rgb(255 255 255 / 2.5%); }
  .disclosure:focus-visible { outline:2px solid var(--sideb-highlight,#d06c70); outline-offset:-2px; border-radius:11px; }
  .disclosure-text { display:flex; flex-direction:column; gap:2px; min-width:0; }
  .disclosure-title { font-size:13.5px; font-weight:500; line-height:18px; }
  .disclosure svg { flex:none; width:14px; height:14px; color:rgb(255 255 255 / 62%); transition:transform 160ms ease; }
  .disclosure[aria-expanded='true'] svg { transform:rotate(180deg); }
  .advanced-body { display:flex; flex-direction:column; gap:18px; padding:6px 16px 16px; }
  .advanced-body[hidden] { display:none; }
  .entry { display:flex; flex-direction:column; gap:7px; min-width:0; }
  .entry label { font-size:12.5px; font-weight:500; line-height:17px; color:#f4f4f7; }
  .inline-input { display:flex; align-items:center; gap:8px; min-width:0; }
  .entry input { flex:1; min-width:0; box-sizing:border-box; height:32px; padding:0 11px; border:1px solid rgb(255 255 255 / 12%); border-radius:8px; background:#141418; color:#f4f4f7; font:inherit; font-size:12.5px; }
  .entry input:focus-visible { outline:2px solid var(--sideb-highlight,#d06c70); outline-offset:1px; }
  .entry input::placeholder { color:rgb(255 255 255 / 45%); }
  .entry p { margin:0; font-size:12px; line-height:17px; color:rgb(255 255 255 / 56%); }
  .error { margin:0; padding:0 4px; font-size:12px; line-height:17px; color:#ffb9c0; }
  .dialog-host { display:contents; }
  .confirm-text { margin:0; font-size:14px; line-height:20px; color:rgb(255 255 255 / 76%); }
  @media (prefers-reduced-motion:reduce) { .disclosure svg { transition:none; } }
</style>
