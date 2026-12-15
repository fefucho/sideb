<script lang="ts">
  interface Option { value: string; label: string }
  interface Props { value: string; options: Option[]; onChange: (value: string) => void; id?: string; label?: string; labelledby?: string; describedby?: string; disabled?: boolean }
  let { value, options, onChange, id, label, labelledby, describedby, disabled = false }: Props = $props();
</script>
<select {id} class="picker" {value} aria-label={label} aria-labelledby={label ? undefined : labelledby} aria-describedby={describedby} {disabled}
  onchange={event => onChange(event.currentTarget.value)}>
  {#each options as option (option.value)}<option value={option.value} selected={option.value === value}>{option.label}</option>{/each}
</select>
<style>
  .picker {
    appearance:none;
    box-sizing:border-box;
    max-width:100%;
    min-width:116px;
    height:30px;
    padding:0 30px 0 11px;
    border:1px solid rgb(255 255 255 / 11%);
    border-radius:8px;
    color:#f2f2f6;
    font:inherit;
    font-size:12.5px;
    font-weight:500;
    cursor:pointer;
    background-color:#26262c;
    background-image:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 12 12'%3E%3Cpath d='M3 4.5 6 7.5 9 4.5' fill='none' stroke='%23b5b5c0' stroke-width='1.5' stroke-linecap='round' stroke-linejoin='round'/%3E%3C/svg%3E");
    background-repeat:no-repeat;
    background-position:right 9px center;
    background-size:12px;
    box-shadow:inset 0 1px 0 rgb(255 255 255 / 4%), 0 1px 2px rgb(0 0 0 / 22%);
    transition:background-color 140ms ease-out, border-color 140ms ease-out;
  }
  .picker:hover:not(:disabled) { border-color:rgb(255 255 255 / 22%); background-color:#2e2e36; }
  .picker:disabled { opacity:.45; cursor:default; }
  .picker:focus-visible { outline:2px solid var(--sideb-highlight, #d06c70); outline-offset:2px; }
  .picker option { background:#1d1d22; color:#f2f2f6; }
</style>
