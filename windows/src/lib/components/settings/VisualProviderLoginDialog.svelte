<script lang="ts">
  import { t } from '$lib/i18n';
  import type { VisualProviderLoginState } from '$lib/visualProvider';
  import ControlButton from '../common/ControlButton.svelte';
  import DialogFrame from '../common/DialogFrame.svelte';

  // The provider's own sign-in page lives in a separate window; this dialog only reports progress.
  interface Props { providerName: string; progress: VisualProviderLoginState; onClose: () => void }
  let { providerName, progress, onClose }: Props = $props();
  const id = $props.id();
</script>

<DialogFrame title={$t('visualProvider.loginSheetTitle', [providerName])} describedBy={`${id}-hint`} width={420} {onClose}>
  <p id={`${id}-hint`}>{$t('windows.visualProvider.loginHint')}</p>
  <div class="progress" role="status" aria-live="polite">
    {#if progress === 'connected'}
      <svg viewBox="0 0 16 16" aria-hidden="true"><circle cx="8" cy="8" r="6.5" /><path d="m5.2 8.2 2 2 3.6-4" /></svg>
      <span class="ok">{$t('visualProvider.accountConnected')}</span>
    {:else if progress === 'failed'}
      <span class="error">{$t('windows.visualProvider.loginFailed')}</span>
    {:else}
      <span class="spinner" aria-hidden="true"></span><span>{$t(progress === 'extracting' ? 'visualProvider.authenticating' : 'windows.visualProvider.loginWaiting')}</span>
    {/if}
  </div>
  {#snippet footer()}<ControlButton onclick={onClose}>{$t('visualProvider.close')}</ControlButton>{/snippet}
</DialogFrame>

<style>
  p { margin:0; font-size:14px; line-height:20px; color:rgb(255 255 255 / 72%); }
  .progress { display:flex; align-items:center; gap:10px; min-height:22px; margin-top:16px; font-size:14px; }
  .ok { color:#7fe3a2; font-weight:500; }
  .error { color:#ffb9c0; }
  svg { width:18px; height:18px; fill:none; stroke:#7fe3a2; stroke-width:1.5; stroke-linecap:round; stroke-linejoin:round; }
  .spinner { box-sizing:border-box; width:16px; height:16px; border-radius:50%; border:2px solid rgb(255 255 255 / 22%); border-top-color:var(--sideb-highlight,#d06c70); animation:spin 900ms linear infinite; }
  @keyframes spin { to { transform:rotate(360deg); } }
  @media (prefers-reduced-motion:reduce) { .spinner { animation:none; border-top-color:rgb(255 255 255 / 60%); } }
</style>
