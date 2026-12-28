<script lang="ts">
  import { t , language, resolveMessage } from '$lib/i18n';
  import type { AccountPlaylistDto as PlaylistDetailDto } from '$lib/account/types';
  import ControlButton from '../common/ControlButton.svelte';
  import DialogFrame from '../common/DialogFrame.svelte';

  interface Props { playlist: PlaylistDetailDto; onDelete: () => Promise<void>; onClose: () => void }
  let { playlist, onDelete, onClose }: Props = $props();
  let pending = $state(false);
  let error = $state<string | null>(null);

  async function confirmDelete() {
    if (pending) return;
    pending = true; error = null;
    try { await onDelete(); onClose(); }
    catch (cause) { error = cause instanceof Error ? cause.message : String(cause); }
    finally { pending = false; }
  }
</script>

<DialogFrame title={$t('windows.playlist.deleteNamed', [playlist.title])} role="alertdialog" describedBy="delete-description" busy={pending} {onClose}>
  <p id="delete-description">{$t('windows.playlist.deleteWarning')}</p>
  {#if error}<p class="error" role="alert">{resolveMessage(error, $language)}</p>{/if}
  {#snippet footer()}
    <ControlButton data-autofocus disabled={pending} onclick={onClose}>{$t('update.cancel')}</ControlButton>
    <ControlButton emphasis="prominent" data-action="delete" disabled={pending} onclick={confirmDelete}>{pending ? $t('windows.ui.deleting') : $t('detail.playlist.delete')}</ControlButton>
  {/snippet}
</DialogFrame>
<style>
  p { margin:0; color:#c3c3cb; font-size:14px; line-height:1.5; } .error { margin-top:12px; color:#ffb4b9; }
</style>
