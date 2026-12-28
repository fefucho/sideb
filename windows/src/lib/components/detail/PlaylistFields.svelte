<script lang="ts">
  import { t } from '$lib/i18n';
  import { PLAYLIST_DESCRIPTION_LIMIT, PLAYLIST_NAME_LIMIT } from '$lib/detail/playlistDraft';
  /** Name, description and privacy, drawn the same when creating and when editing. */
  let { name = $bindable(), description = $bindable(), privacy = $bindable(), disabled = false }: { name: string; description: string; privacy: string; disabled?: boolean } = $props();
  const id = $props.id();
  const choices = [['PUBLIC', 'detail.playlistEditor.public', 'windows.creator.publicHint'], ['UNLISTED', 'detail.playlistEditor.unlisted', 'windows.creator.unlistedHint'], ['PRIVATE', 'detail.playlistEditor.private', 'windows.creator.privateHint']];
</script>
<div class="field"><div class="line"><label for={`${id}-name`}>{$t('windows.ui.name')}</label><span class="counter" class:near={name.length > PLAYLIST_NAME_LIMIT - 20} aria-hidden="true">{name.length}/{PLAYLIST_NAME_LIMIT}</span></div>
  <input id={`${id}-name`} data-autofocus bind:value={name} maxlength={PLAYLIST_NAME_LIMIT} autocomplete="off" placeholder={$t('windows.creator.namePlaceholder')} {disabled} /></div>
<div class="field"><label for={`${id}-description`}>{$t('detail.playlistEditor.description')}</label>
  <textarea id={`${id}-description`} bind:value={description} maxlength={PLAYLIST_DESCRIPTION_LIMIT} rows="1" placeholder={$t('windows.creator.descriptionPlaceholder')} {disabled}></textarea></div>
<fieldset {disabled}><legend>{$t('windows.ui.privacy')}</legend>
  <div class="choices">{#each choices as [value, label, hint] (value)}
    <label class="choice" class:chosen={privacy === value}><input type="radio" name={`${id}-privacy`} {value} bind:group={privacy} />
      <svg viewBox="0 0 20 20" aria-hidden="true">{#if value === 'PUBLIC'}<circle cx="10" cy="10" r="7" /><path d="M3 10h14M10 3c2.4 2.2 3 4.6 3 7s-.6 4.8-3 7c-2.4-2.2-3-4.6-3-7s.6-4.8 3-7Z" />{:else if value === 'UNLISTED'}<path d="m8.5 11.5 3-3M9.5 6.5l1.6-1.6a2.8 2.8 0 0 1 4 4l-1.6 1.6M10.5 13.5l-1.6 1.6a2.8 2.8 0 0 1-4-4l1.6-1.6" />{:else}<rect x="4.5" y="9" width="11" height="7.5" rx="2" /><path d="M7 9V6.8a3 3 0 0 1 6 0V9" />{/if}</svg>
      <span><b>{$t(label)}</b><small>{$t(hint)}</small></span></label>
  {/each}</div></fieldset>
<style>
  .field { display:flex; flex:none; flex-direction:column; gap:6px; } .line { display:flex; justify-content:space-between; }
  label, legend { color:#e2e2e7; font-size:13px; line-height:18px; font-weight:600; } legend { margin-bottom:6px; padding:0; }
  .counter { color:#94949d; font-size:12px; line-height:18px; font-variant-numeric:tabular-nums; } .counter.near { color:#ffb4b9; }
  .field input, textarea { box-sizing:border-box; width:100%; padding:0 12px; border:1px solid rgb(255 255 255 / 14%); border-radius:10px; color:#f7f7f8; background:#1b1b1f; font:inherit; font-size:14px; line-height:20px; outline:0; }
  .field input { height:40px; } textarea { min-height:40px; max-height:120px; padding-block:9px; resize:none; field-sizing:content; }
  ::placeholder { color:#8b8b94; opacity:1; }
  .field input:focus-visible, textarea:focus-visible { border-color:var(--sideb-highlight); box-shadow:0 0 0 1px var(--sideb-highlight); }
  fieldset { flex:none; min-width:0; margin:0; padding:0; border:0; }
  .choices { display:grid; grid-template-columns:repeat(3,minmax(0,1fr)); gap:8px; }
  .choice { position:relative; display:flex; align-items:flex-start; gap:9px; box-sizing:border-box; padding:9px 11px; border:1px solid rgb(255 255 255 / 12%); border-radius:10px; background:rgb(255 255 255 / 4%); cursor:pointer; }
  .choice:hover { background:rgb(255 255 255 / 8%); } .choice.chosen { border-color:color-mix(in srgb,var(--sideb-highlight) 75%,transparent); background:color-mix(in srgb,var(--sideb-accent) 24%,transparent); }
  .choice input { position:absolute; inset:0; margin:0; opacity:0; cursor:pointer; } .choice:has(:focus-visible) { outline:2px solid var(--sideb-highlight); outline-offset:2px; }
  .choice svg { flex:none; width:18px; height:18px; fill:none; stroke:#c3c3cb; stroke-width:1.4; stroke-linecap:round; stroke-linejoin:round; } .chosen svg { stroke:#fff; }
  .choice b, small { display:block; } .choice b { font-size:13px; line-height:18px; } small { margin-top:1px; color:#b0b0b9; font-size:12px; line-height:15px; font-weight:400; }
  fieldset:disabled .choice { opacity:.6; cursor:default; }
  @media (forced-colors:active) { .choice.chosen { border:2px solid Highlight; } }
</style>
