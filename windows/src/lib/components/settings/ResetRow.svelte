<script lang="ts">
  import { t } from '$lib/i18n';
  import ControlButton from '../common/ControlButton.svelte';
  import SettingsRow from './SettingsRow.svelte';
  /** Every "back to the original values" action: same verb, same side, off when there is nothing to restore (CFG-24). */
  let { title, subtitle, disabled, onReset }: { title: string; subtitle: string; disabled: boolean; onReset: () => void } = $props();
</script>
<SettingsRow {title} {subtitle}>
  {#snippet children({ labelId })}
    <ControlButton size="utility" {disabled} aria-describedby={labelId} onclick={onReset}>{$t('windows.settings.reset')}</ControlButton>
  {/snippet}
</SettingsRow>
