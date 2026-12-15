<script lang="ts">
  interface Props { checked: boolean; onChange: (checked: boolean) => void; id?: string; label?: string; labelledby?: string; describedby?: string; disabled?: boolean }
  let { checked, onChange, id, label, labelledby, describedby, disabled = false }: Props = $props();
</script>
<!-- Controlled switch: the parent owns the value, so a rejected change leaves the control as it was. -->
<button type="button" role="switch" {id} class="switch" aria-checked={checked} aria-label={label} aria-labelledby={label ? undefined : labelledby}
  aria-describedby={describedby} {disabled} onclick={() => onChange(!checked)}><span class="knob" aria-hidden="true"></span></button>
<style>
  .switch {
    position:relative;
    flex:none;
    box-sizing:border-box;
    width:38px;
    height:22px;
    padding:0;
    border:1px solid rgb(255 255 255 / 14%);
    border-radius:999px;
    background:#2a2a31;
    box-shadow:inset 0 1px 2px rgb(0 0 0 / 35%);
    cursor:pointer;
    transition:background-color 160ms ease, border-color 160ms ease;
  }
  .switch[aria-checked='true'] {
    border-color:color-mix(in srgb, var(--sideb-highlight, #d06c70) 65%, transparent);
    background:var(--sideb-accent, #a33d45);
    box-shadow:inset 0 1px 0 rgb(255 255 255 / 12%);
  }
  .switch:hover:not(:disabled) { border-color:rgb(255 255 255 / 28%); }
  .switch[aria-checked='true']:hover:not(:disabled) { background:#b44750; }
  .knob {
    position:absolute;
    top:2px;
    left:2px;
    width:16px;
    height:16px;
    border-radius:50%;
    background:#f7f7fa;
    box-shadow:0 1px 3px rgb(0 0 0 / 45%);
    transition:transform 170ms cubic-bezier(0.22, 1, 0.36, 1);
  }
  .switch[aria-checked='true'] .knob { transform:translateX(16px); }
  .switch:disabled { opacity:.4; cursor:default; }
  .switch:focus-visible { outline:2px solid var(--sideb-highlight, #d06c70); outline-offset:2px; }
  @media (prefers-reduced-motion:reduce) { .switch, .knob { transition:none; } }
</style>
