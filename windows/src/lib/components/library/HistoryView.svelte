<script lang="ts">
  import ControlButton from '$lib/components/common/ControlButton.svelte';
  import PageHeader from '../common/PageHeader.svelte';
  import SectionHeading from '../common/SectionHeading.svelte';
  import { t , language, resolveMessage } from '$lib/i18n';
  import type { HistoryGroupDto, AccountSongDto } from '$lib/account/types';
  import { providerDate } from '$lib/i18n/presentation';
  import VirtualStack from '../common/VirtualStack.svelte';
  import AccountTrackTable from './AccountTrackTable.svelte';
  interface Props {
    loggedIn: boolean; groups: HistoryGroupDto[]; loading: boolean; error: string | null;
    currentTrackId: string | null; isPlaying: boolean; likedIds: Set<string>; pendingIds: Set<string>;
    onLogin: () => void; onRefresh: () => void; onPlay: (items: AccountSongDto[], index: number) => void;
    onToggleLike: (song: AccountSongDto) => void; onToggleSaved: (song: AccountSongDto) => void;
    onOpenArtist: (id: string) => void; onOpenAlbum: (id: string) => void;
  }
  let { loggedIn, groups, loading, error, currentTrackId, isPlaying, likedIds, pendingIds,
    onLogin, onRefresh, onPlay, onToggleLike, onToggleSaved, onOpenArtist, onOpenAlbum }: Props = $props();
  const allTracks = $derived(groups.flatMap(group => group.items));
</script>
<section class="history" aria-busy={loading}>
  <PageHeader title={$t('sidebar.history')} onRefresh={loggedIn?onRefresh:undefined} refreshing={loading} refreshLabel={$t('windows.ui.refreshHistory')} />
  {#if !loggedIn}<div class="state"><h2>{$t('windows.ui.signInToSeeYourHistory')}</h2><ControlButton emphasis="prominent" onclick={onLogin}>{$t('account.sign_in')}</ControlButton></div>
  {:else if loading && !allTracks.length}<div class="state" role="status">{$t('windows.ui.loadingHistory')}</div>
  {:else if error && !allTracks.length}<div class="state" role="alert"><h2>{$t('history.error.load')}</h2><p>{resolveMessage(error, $language)}</p><ControlButton onclick={onRefresh}>{$t('sidebar.retry')}</ControlButton></div>
  {:else if !allTracks.length}<div class="state"><h2>{$t('history.empty')}</h2></div>
  {:else}
    {#if error}<p class="error" role="alert">{resolveMessage(error, $language)}</p>{/if}
    <VirtualStack items={groups.map((group,index)=>({...group,index,offset:groups.slice(0,index).reduce((sum,g)=>sum+g.items.length,0)}))} key={group=>`${group.title}:${group.index}`} height={group=>group.items.length*52+44+24}>
      {#snippet children(group)}
      {@const offset = group.offset}
      {@const date = providerDate(group.title, $language)}
      <section aria-label={date}><SectionHeading title={date} />
        <AccountTrackTable items={group.items} source={{kind:"history",id:"history"}} indexOffset={offset} {currentTrackId} {isPlaying} {likedIds} {pendingIds} numbered
          onPlay={(index) => onPlay(allTracks, offset + index)} {onToggleLike} {onToggleSaved} {onOpenArtist} {onOpenAlbum} />
      </section>
      {/snippet}
    </VirtualStack>
  {/if}
</section>
<style>
  .history { --section-heading-inset:var(--page-gutter); min-width:0; padding-bottom:130px; color:#f7f7f8; }
  .state { min-height:300px; display:flex; flex-direction:column; align-items:center; justify-content:center; gap:14px; color:#aaaab1; }
  .state h2 { font-size:17px; } .error { margin:14px var(--page-gutter); color:#ffd5d5; }
</style>
