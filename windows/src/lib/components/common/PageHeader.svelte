<script lang="ts">
  import type { Snippet } from 'svelte';
  import { t } from '$lib/i18n';
  import ControlButton from './ControlButton.svelte';
  import MenuIcon from '../menu/MenuIcon.svelte';

  /** Page title line shared by Inicio, Explorar, Biblioteca, Historial y Buscar (GEN-16). */
  interface Props {
    title: string;
    onRefresh?: () => void;
    refreshing?: boolean;
    refreshLabel?: string;
    /** Controls at the end of the title line. */
    actions?: Snippet;
    /** Tabs or filters below it. */
    children?: Snippet;
  }
  let { title, onRefresh, refreshing = false, refreshLabel, actions, children }: Props = $props();
</script>

<header class="page-header">
  <div class="page-title">
    <h1>{title}</h1>
    {#if onRefresh}<ControlButton iconOnly emphasis="quiet" loading={refreshing} loadingFeedback="subtle" aria-label={refreshLabel ?? $t('common.refresh')} title={refreshLabel ?? $t('common.refresh')} onclick={onRefresh}><MenuIcon name="refresh" /></ControlButton>{/if}
    <span class="space"></span>
    {@render actions?.()}
  </div>
  {@render children?.()}
</header>

<style>
  .page-header { display:flex; flex-direction:column; gap:var(--page-header-gap); padding:var(--page-header-top) var(--page-gutter) var(--page-header-bottom); min-width:0; }
  .page-title { display:flex; align-items:center; gap:8px; min-width:0; min-height:48px; }
  h1 { min-width:0; margin:0; overflow:hidden; font-size:var(--page-title-size); line-height:1.2; font-weight:700; letter-spacing:-.4px; text-overflow:ellipsis; white-space:nowrap; }
  .space { flex:1; min-width:0; }
</style>
