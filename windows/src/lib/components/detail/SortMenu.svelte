<script lang="ts">
  import { t } from '$lib/i18n';
  import type { TrackOrder } from '$lib/detail/projection';
  import ChoiceMenu, { type ChoiceGroup } from '../common/ChoiceMenu.svelte';
  import MenuIcon from '../menu/MenuIcon.svelte';

  /** The only place to sort a playlist: above, how it is seen here; below, the order kept in the account (PLA-10). */
  interface Props { order: TrackOrder; disabled?: boolean; savedSort?: string | null; onOrder: (order: TrackOrder) => void; /** Own playlists only. */ onSaveSort?: (sort: string) => void }
  let { order, disabled = false, savedSort, onOrder, onSaveSort }: Props = $props();
  const views: [TrackOrder, string][] = [['custom', 'library.sort.original'], ['title', 'metadata.song'], ['artist', 'menu.sort_artist'], ['album', 'metadata.album'], ['duration', 'detail.track.duration']];
  const saved: [string, string][] = [['default', 'windows.sort.manual'], ['newest', 'menu.sort_newest'], ['oldest', 'menu.sort_oldest'], ['title', 'metadata.song'], ['artist', 'menu.sort_artist'], ['album', 'metadata.album']];
  const current = $derived($t(views.find(view => view[0] === order)?.[1] ?? 'library.sort.original'));
  const options = (list: [string, string][]) => list.map(([value, label]) => ({ value, label: $t(label) }));
  const groups = $derived<ChoiceGroup[]>([
    { label: $t('windows.sort.view'), value: order, options: options(views), onSelect: value => onOrder(value as TrackOrder) },
    ...(onSaveSort ? [{ label: $t('windows.sort.save'), value: savedSort ?? 'default', options: options(saved), onSelect: (value: string) => onSaveSort?.(value) }] : []),
  ]);
</script>
<ChoiceMenu iconOnly {disabled} selected={order !== 'custom'} data-sort-trigger label={$t('menu.sort')} triggerLabel={$t('windows.sort.active', [current])} {groups}><MenuIcon name="sort" /></ChoiceMenu>
