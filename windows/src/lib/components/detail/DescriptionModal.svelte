<script lang="ts">
  import { t } from '$lib/i18n';
  import { overlayScrollbar } from '$lib/scroll/overlayScrollbar';
  import ControlButton from '../common/ControlButton.svelte';
  import DialogFrame from '../common/DialogFrame.svelte';
  interface Props { title: string; description: string; onClose: () => void }
  let { title, description, onClose }: Props = $props();
</script>
<DialogFrame {title} width={620} {onClose}>
  <!-- svelte-ignore a11y_no_noninteractive_tabindex -->
  <div class="text" tabindex="0" role="document" aria-label={$t('windows.ui.description')} use:overlayScrollbar>{description}</div>
  {#snippet footer()}<ControlButton data-autofocus onclick={onClose}>{$t('windows.detail.close')}</ControlButton>{/snippet}
</DialogFrame>
<style>
  .text { max-height:min(58vh,520px); overflow:auto; color:#d2d2d8; font-size:14px; line-height:1.65; white-space:pre-wrap; overflow-wrap:anywhere; outline:0; }
  .text:focus-visible { box-shadow:inset 2px 0 var(--sideb-highlight); }
</style>
