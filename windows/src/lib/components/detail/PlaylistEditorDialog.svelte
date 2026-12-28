<script lang="ts">
  import { untrack } from 'svelte';
  import { t, language, resolveMessage, type AppMessage } from '$lib/i18n';
  import type { AccountPlaylistDto as PlaylistDetailDto } from '$lib/account/types';
  import { playlistProblem, type PlaylistDetails } from '$lib/detail/playlistDraft';
  import ControlButton from '../common/ControlButton.svelte';
  import DialogFrame from '../common/DialogFrame.svelte';
  import PlaylistFields from './PlaylistFields.svelte';

  interface Props { playlist: PlaylistDetailDto; onSave: (details: PlaylistDetails) => Promise<void>; onClose: () => void }
  let { playlist, onSave, onClose }: Props = $props();
  let name = $state(untrack(() => playlist.title));
  let description = $state(untrack(() => playlist.description ?? ''));
  let privacy = $state(untrack(() => (playlist.privacy ?? 'PRIVATE').toUpperCase()));
  let pending = $state(false);
  let error = $state<AppMessage | string | null>(null);
  const form = $props.id();

  async function submit(event: SubmitEvent) {
    event.preventDefault();
    if (pending) return;
    error = playlistProblem({ name, description, privacy });
    if (error) return;
    pending = true;
    try { await onSave({ name: name.trim(), description: description.trim(), privacy }); onClose(); }
    catch (cause) { error = cause instanceof Error ? cause.message : String(cause); }
    finally { pending = false; }
  }
</script>

<DialogFrame title={$t('detail.playlistEditor.editTitle')} width={580} busy={pending} {onClose}>
  <form id={form} onsubmit={submit}>
    <PlaylistFields bind:name bind:description bind:privacy disabled={pending} />
    {#if error}<p role="alert">{resolveMessage(error, $language)}</p>{/if}
  </form>
  {#snippet footer()}
    <ControlButton disabled={pending} onclick={onClose}>{$t('update.cancel')}</ControlButton>
    <ControlButton emphasis="prominent" type="submit" {form} disabled={pending || !name.trim()}>{pending ? $t('windows.ui.saving') : $t('windows.ui.saveChanges')}</ControlButton>
  {/snippet}
</DialogFrame>
<style> form { display:flex; flex-direction:column; gap:16px; padding-block:2px; } p { margin:0; color:#ffb4b9; font-size:13px; } </style>
