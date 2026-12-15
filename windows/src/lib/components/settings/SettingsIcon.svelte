<script lang="ts">
  import type { SettingsCategoryId } from './settingsCategories';
  let { name }: { name: SettingsCategoryId } = $props();
</script>
<!-- Monochrome outline glyphs on a 24px grid; stroke follows currentColor. -->
<svg viewBox="0 0 24 24" aria-hidden="true" focusable="false">
  {#if name === 'general'}
    <circle cx="12" cy="12" r="3" />
    <path d="M12 3.5v2.2M12 18.3v2.2M3.5 12h2.2M18.3 12h2.2M6 6l1.5 1.5M16.5 16.5 18 18M18 6l-1.5 1.5M7.5 16.5 6 18" />
    <circle cx="12" cy="12" r="6.4" />
  {:else if name === 'playback'}
    <circle cx="12" cy="12" r="8.8" />
    <path d="M10.2 8.6v6.8l5.5-3.4z" />
  {:else if name === 'lyrics'}
    <path d="M5 6.5h14M5 11h10M5 15.5h7" />
    <circle cx="17.5" cy="16.5" r="2" />
    <path d="M19.5 16.5V10.5l2-.6" />
  {:else if name === 'appearance'}
    <circle cx="12" cy="12" r="8.8" />
    <path d="M12 3.2v17.6" />
    <path d="M12 7.5a4.5 4.5 0 0 1 0 9" />
  {:else if name === 'shortcuts'}
    <rect x="3" y="6" width="18" height="12" rx="2.4" />
    <path d="M7 10h.01M10.5 10h.01M14 10h.01M17.5 10h.01M7.5 14h9" />
  {:else if name === 'homeFeed'}
    <path d="M4 11.2 12 4l8 7.2V19a1 1 0 0 1-1 1h-4.5v-5.5h-5V20H5a1 1 0 0 1-1-1z" />
  {:else if name === 'visualProviders'}
    <rect x="3.5" y="5" width="17" height="14" rx="2.4" />
    <path d="M8 15.5 11.2 12l2.6 2.6 2.2-2.2 2 2.1" />
    <circle cx="8.5" cy="9.2" r="1.1" />
  {:else if name === 'storage'}
    <ellipse cx="12" cy="6.5" rx="7.5" ry="3" />
    <path d="M4.5 6.5v5c0 1.66 3.36 3 7.5 3s7.5-1.34 7.5-3v-5" />
    <path d="M4.5 11.5v5c0 1.66 3.36 3 7.5 3s7.5-1.34 7.5-3v-5" />
  {:else}
    <circle cx="12" cy="12" r="8.8" />
    <circle cx="12" cy="9.8" r="2.9" />
    <path d="M6.6 18.1c1.3-2.1 3.1-3.1 5.4-3.1s4.1 1 5.4 3.1" />
  {/if}
</svg>
<style>
  svg { width:100%; height:100%; fill:none; stroke:currentColor; stroke-width:1.65; stroke-linecap:round; stroke-linejoin:round; }
</style>
