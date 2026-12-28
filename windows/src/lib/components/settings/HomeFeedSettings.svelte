<script lang="ts">
  import { t, language } from '$lib/i18n';
  import { providerHeading } from '$lib/i18n/presentation';
  import { defaults, move, normalized, orderCategories, type CollectionKind, type HomeSettings } from '$lib/home/settings';
  import ControlButton from '../common/ControlButton.svelte';
  import ControlSegments from '../common/ControlSegments.svelte';
  import VirtualStack from '../common/VirtualStack.svelte';
  import ResetRow from './ResetRow.svelte';
  import SettingsGroup from './SettingsGroup.svelte';
  import SettingsRow from './SettingsRow.svelte';
  import SettingsSelect from './SettingsSelect.svelte';
  import SettingsSortRow from './SettingsSortRow.svelte';
  interface Category { key: string; title: string }
  interface Props { settings: HomeSettings; kind: CollectionKind; categories: Category[]; libraryError: string | null; onChange: (settings: HomeSettings) => void; onKind: (kind: CollectionKind) => void; onRetryLibrary: () => void; scrollSelector: string }
  let { settings, kind, categories, libraryError, onChange, onKind, onRetryLibrary, scrollSelector }: Props = $props();
  /** Same height as `SettingsSortRow` without an explanation, plus its divider. */
  const SHELF_HEIGHT = 45;
  let query = $state('');
  const field = $derived(kind === 'albums' ? 'albumSources' : 'playlistSources');
  const sources = $derived(settings[field]);
  const sourcesUntouched = $derived(JSON.stringify(sources) === JSON.stringify(defaults()[field]));
  const ordered = $derived(settings.categoryOrderMode === 'custom' ? [...categories].sort((a, b) => { const rank = (key: string) => { const i = settings.categoryOrder.indexOf(key); return i < 0 ? 1e9 : i; }; return rank(a.key) - rank(b.key); }) : categories);
  const filtered = $derived(ordered.filter(category => normalized(category.title).includes(normalized(query)) || normalized(providerHeading(category.title, $language)).includes(normalized(query))));
  const hidden = $derived(settings.hiddenCategoryKeys.length);
  function moveSource(from: number, to: number) { onChange({ ...settings, [field]: move(sources, from, to) }); }
  function moveCategory(from: number, to: number) { onChange(orderCategories(settings, move(ordered.map(category => category.key), from, to))); }
  function toggleCategory(key: string, show: boolean) { onChange({ ...settings, hiddenCategoryKeys: show ? settings.hiddenCategoryKeys.filter(k => k !== key) : [...settings.hiddenCategoryKeys, key] }); }
  /** The personal order is kept while another one is in use, so choosing «Personalizado» again brings it back. */
  function chooseOrder(mode: string) {
    if (mode === 'custom') onChange(settings.categoryOrder.length ? { ...settings, categoryOrderMode: 'custom' } : orderCategories(settings, ordered.map(category => category.key)));
    else onChange({ ...settings, categoryOrderMode: mode === 'youtube' ? 'youtube' : 'sideB' });
  }
</script>
<div class="stack">
  <SettingsGroup settingId="home-sources" title={$t('windows.settings.home.featured')} intro={$t('windows.settings.home.featured.hint')}>
    <SettingsRow title={$t('windows.settings.home.kind')} subtitle={$t('windows.settings.home.kind.hint')}>
      {#snippet children()}
        <ControlSegments id="settings-featured-kind" appearance="toolbar" label={$t('settings.featuredKind')} value={kind} onChange={onKind}
          options={[{ id: 'albums', label: $t('sidebar.albums') }, { id: 'playlists', label: $t('windows.ui.playlists') }]} />
      {/snippet}
    </SettingsRow>
    <div class="list" data-flush data-sort-list role="list" aria-label={$t('windows.settings.home.featured')}>
      {#each sources as row, index (row.source)}
        <SettingsSortRow list={`home-${field}`} itemId={row.source} title={$t('settings.source.' + row.source)} {index} count={sources.length} checked={row.enabled}
          onMove={moveSource} onToggle={enabled => onChange({ ...settings, [field]: sources.map(r => r.source === row.source ? { ...r, enabled } : r) })} />
      {/each}
    </div>
    {#if !sources.some(s => s.enabled)}<p class="note" role="status">{$t('settings.enableSource')}</p>{/if}
    {#if libraryError}
      <div class="note-row"><p class="error" role="alert">{$t('settings.libraryError')}</p><ControlButton size="utility" onclick={onRetryLibrary}>{$t('settings.retryLibrary')}</ControlButton></div>
    {/if}
    <ResetRow title={$t('windows.settings.home.resetSources')} subtitle={$t('windows.settings.home.resetSources.hint')} disabled={sourcesUntouched} onReset={() => onChange({ ...settings, [field]: defaults()[field] })} />
  </SettingsGroup>

  <SettingsGroup settingId="home-shelves" title={$t('windows.settings.home.shelves')} intro={$t('windows.settings.home.shelves.hint')}>
    <SettingsRow settingId="home-order" title={$t('windows.settings.home.order')} subtitle={$t('windows.settings.home.order.hint')}>
      {#snippet children({ labelId, hintId })}
        <SettingsSelect id="home-order-picker" labelledby={labelId} describedby={hintId} value={settings.categoryOrderMode} onChange={chooseOrder}
          options={[{ value: 'sideB', label: $t('windows.settings.home.order.sideB') }, { value: 'youtube', label: $t('windows.settings.home.order.youtube') }, { value: 'custom', label: $t('windows.settings.home.order.custom') }]} />
      {/snippet}
    </SettingsRow>
    <SettingsRow title={hidden ? $t('windows.settings.home.hidden', [String(hidden)]) : $t('windows.settings.home.noneHidden')}>
      {#snippet children()}
        <ControlButton id="home-show-all" size="utility" disabled={!hidden} onclick={() => onChange({ ...settings, hiddenCategoryKeys: [] })}>{$t('windows.settings.home.showAll')}</ControlButton>
      {/snippet}
    </SettingsRow>
    {#if categories.length > 8}
      <label class="filter" data-flush><svg viewBox="0 0 16 16" aria-hidden="true"><circle cx="7" cy="7" r="4.5" /><path d="m10.5 10.5 3 3" /></svg>
        <input type="search" aria-label={$t('settings.searchCategory')} placeholder={$t('settings.searchCategory')} bind:value={query} /></label>
    {/if}
    {#if !categories.length}<p class="note quiet">{$t('settings.categoriesLoading')}</p>{:else if !filtered.length}<p class="note quiet">{$t('settings.noCategories')}</p>{/if}
    {#if filtered.length}
      <div class="shelves" data-flush data-sort-list role="list" aria-label={$t('windows.settings.home.shelves')}>
        <VirtualStack items={filtered} height={() => SHELF_HEIGHT} key={category => category.key} {scrollSelector}>
          {#snippet children(category)}
            {@const title = providerHeading(category.title, $language)}
            <div class="shelf">
              <SettingsSortRow list="home-shelves" itemId={category.key} {title} index={ordered.findIndex(c => c.key === category.key)} count={ordered.length}
                switchLabel={$t('windows.settings.showCategory', [title])} checked={!settings.hiddenCategoryKeys.includes(category.key)}
                onMove={moveCategory} onToggle={show => toggleCategory(category.key, show)} />
            </div>
          {/snippet}
        </VirtualStack>
      </div>
    {/if}
  </SettingsGroup>
</div>
<style>
  .stack { display:flex; flex-direction:column; gap:22px; min-width:0; }
  .list > :global(:not(:first-child)) { border-top:1px solid rgb(255 255 255 / 6%); }
  .shelf { box-sizing:border-box; height:45px; border-bottom:1px solid rgb(255 255 255 / 6%); }
  .shelves { margin-bottom:-1px; }
  .note { margin:0; font-size:12px; line-height:17px; color:#f2b66b; }
  .note.quiet { color:rgb(255 255 255 / 56%); }
  .note-row { display:flex; align-items:center; justify-content:space-between; gap:12px; }
  .error { margin:0; font-size:12px; line-height:17px; color:#ffb9c0; }
  .filter { display:flex; align-items:center; gap:10px; height:44px; box-sizing:border-box; padding:0 16px; color:rgb(255 255 255 / 56%); }
  .filter:focus-within { box-shadow:inset 0 0 0 1px color-mix(in srgb, var(--sideb-highlight, #d06c70) 75%, transparent); color:rgb(255 255 255 / 80%); }
  .filter svg { width:14px; height:14px; flex:none; fill:none; stroke:currentColor; stroke-width:1.5; stroke-linecap:round; }
  .filter input { flex:1; min-width:0; box-sizing:border-box; height:100%; border:0; outline:0; background:transparent; color:#f4f4f7; font:inherit; font-size:13px; }
  .filter input::placeholder { color:rgb(255 255 255 / 56%); }
</style>
