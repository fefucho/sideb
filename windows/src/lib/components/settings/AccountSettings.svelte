<script lang="ts">
  import { getContext, onMount } from 'svelte';
  import { t, language, resolveMessage } from '$lib/i18n';
  import { appPreferences } from '$lib/settings/appPreferences';
  import ControlButton from '../common/ControlButton.svelte';
  import SettingsGroup from './SettingsGroup.svelte';
  import SettingsRow from './SettingsRow.svelte';
  import SettingsSwitch from './SettingsSwitch.svelte';
  import { SETTINGS_HOST_CONTEXT, type SettingsHost } from './settingsCategories';

  const host = getContext<SettingsHost | undefined>(SETTINGS_HOST_CONTEXT);
  const auth = $derived(host?.auth);
  let historyPending = $state(false);

  onMount(() => { void appPreferences.syncFromBackend(); });

  const initials = $derived.by(() => {
    const label = auth?.name?.trim() || auth?.handle?.replace(/^@/, '').trim() || '';
    if (!label) return '';
    return label.split(/\s+/).slice(0, 2).map(part => part[0]?.toUpperCase() ?? '').join('');
  });

  /** What the code really contacts besides YouTube Music: lyrics.rs, genius.rs, animated_artwork, spotify-canvas/jam and the updater. */
  const services = $derived([
    { name: $t('windows.settings.privacy.lyrics'), detail: $t('windows.settings.privacy.lyrics.detail') },
    { name: $t('windows.settings.privacy.genius'), detail: $t('windows.settings.privacy.genius.detail') },
    { name: $t('windows.settings.privacy.artwork'), detail: $t('windows.settings.privacy.artwork.detail') },
    { name: $t('windows.settings.privacy.spotify'), detail: $t('windows.settings.privacy.spotify.detail') },
    { name: $t('windows.settings.privacy.github'), detail: $t('windows.settings.privacy.github.detail') },
  ]);

  async function toggleHistory(enabled: boolean) {
    if (historyPending) return;
    historyPending = true;
    try { await appPreferences.update({ enableHistory: enabled }); }
    catch { /* Reverted by store. */ }
    finally { historyPending = false; }
  }
</script>
<div class="stack">
  {#if host && auth}
    <SettingsGroup>
      <div class="account">
        {#if auth.state === 'ready'}
          {#if auth.thumbnail}
            <img class="avatar" src={auth.thumbnail} alt="" />
          {:else}
            <span class="avatar fallback" aria-hidden="true">
              {#if initials}<span class="initials">{initials}</span>{:else}
                <svg viewBox="0 0 20 20"><circle cx="10" cy="7.2" r="3.2" /><path d="M4.5 16.5a5.5 5.5 0 0 1 11 0" /></svg>
              {/if}
            </span>
          {/if}
          <div class="who">
            <div class="name-line">
              <strong>{auth.name ?? $t('account.user')}</strong>
              <span class="badge ready">{$t('windows.ui.signedIn')}</span>
            </div>
            {#if auth.handle}<span>{auth.handle}</span>{/if}
            {#if auth.email}<small>{auth.email}</small>{/if}
          </div>
          <ControlButton size="utility" onclick={() => host.logout()}>{$t('account.sign_out')}</ControlButton>
        {:else}
          <span class="avatar fallback" aria-hidden="true">
            <svg viewBox="0 0 20 20"><circle cx="10" cy="7.2" r="3.2" /><path d="M4.5 16.5a5.5 5.5 0 0 1 11 0" /></svg>
          </span>
          <div class="who">
            <div class="name-line">
              <strong>{$t('account.guest_mode')}</strong>
            </div>
            <span>{$t('windows.settings.guestHint')}</span>
            {#if auth.message}<small class="error" role="alert">{resolveMessage(auth.message, $language)}</small>{/if}
          </div>
          {#if auth.state === 'authorizing'}
            <ControlButton size="utility" onclick={() => host.cancelLogin()}>{$t('windows.ui.cancelSignIn')}</ControlButton>
          {:else}
            <ControlButton size="utility" emphasis="prominent" onclick={() => host.login()}>{$t('account.sign_in_ellipsis')}</ControlButton>
          {/if}
        {/if}
      </div>
    </SettingsGroup>
  {/if}

  <SettingsGroup settingId="privacy" title={$t('windows.settings.group.privacy')} footer={$t('windows.settings.privacy.session')}>
    <SettingsRow settingId="enable-history" title={$t('windows.settings.enableHistory')} subtitle={$t('windows.settings.enableHistory.hint')}>
      {#snippet children({ labelId, hintId })}
        <SettingsSwitch id="enable-history-toggle" labelledby={labelId} describedby={hintId} checked={$appPreferences.enableHistory} disabled={historyPending} onChange={enabled => void toggleHistory(enabled)} />
      {/snippet}
    </SettingsRow>
  </SettingsGroup>

  <SettingsGroup settingId="external-services" title={$t('windows.settings.privacy.servicesTitle')} intro={$t('windows.settings.privacy.services')}>
    <dl class="services">
      {#each services as service (service.name)}<div><dt>{service.name}</dt><dd>{service.detail}</dd></div>{/each}
    </dl>
  </SettingsGroup>
</div>
<style>
  .stack { display:flex; flex-direction:column; gap:22px; min-width:0; }
  .account { display:flex; align-items:center; gap:16px; min-width:0; padding:4px 0; }
  .avatar {
    flex:none;
    width:52px;
    height:52px;
    border-radius:50%;
    object-fit:cover;
    border:1px solid rgb(255 255 255 / 12%);
    box-shadow:0 4px 12px rgb(0 0 0 / 35%);
  }
  .avatar.fallback {
    display:inline-flex;
    align-items:center;
    justify-content:center;
    background:linear-gradient(145deg, rgb(255 255 255 / 10%), rgb(255 255 255 / 4%));
    color:rgb(255 255 255 / 72%);
  }
  .avatar.fallback svg { width:22px; height:22px; fill:none; stroke:currentColor; stroke-width:1.6; stroke-linecap:round; stroke-linejoin:round; }
  .initials { font-size:16px; font-weight:600; letter-spacing:0.02em; color:#f4f4f7; }
  .who { display:flex; flex-direction:column; gap:3px; flex:1 1 auto; min-width:0; overflow-wrap:anywhere; }
  .name-line { display:flex; align-items:center; gap:8px; flex-wrap:wrap; }
  .who strong { font-size:15px; font-weight:600; line-height:20px; color:#f5f5f8; letter-spacing:-0.01em; }
  .who span { font-size:12.5px; line-height:17px; color:rgb(255 255 255 / 56%); }
  .who small { font-size:12px; line-height:16px; color:rgb(255 255 255 / 56%); }
  .who .error { color:#ffb9c0; }
  .badge {
    padding:2px 8px;
    border-radius:999px;
    font-size:10.5px;
    font-weight:600;
    line-height:15px;
    letter-spacing:0.01em;
  }
  .badge.ready {
    background:rgb(64 176 112 / 18%);
    border:1px solid rgb(127 227 162 / 28%);
    color:#9be7b6;
  }
  .services { display:flex; flex-direction:column; gap:8px; margin:0; }
  .services > div { display:grid; grid-template-columns:180px minmax(0, 1fr); gap:16px; font-size:12.5px; line-height:18px; }
  dt { color:#f4f4f7; font-weight:500; }
  dd { margin:0; color:rgb(255 255 255 / 62%); }
</style>
