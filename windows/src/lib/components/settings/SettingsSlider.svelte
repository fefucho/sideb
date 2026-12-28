<script lang="ts">
  interface Props {
    value: number;
    min: number;
    max: number;
    step?: number;
    unit?: string;
    onChange: (value: number) => void;
    id?: string;
    label?: string;
    labelledby?: string;
    describedby?: string;
    disabled?: boolean;
  }
  let { value, min, max, step = 1, unit = '', onChange, id, label, labelledby, describedby, disabled = false }: Props = $props();
  const percent = $derived(max > min ? Math.max(0, Math.min(100, ((value - min) / (max - min)) * 100)) : 0);
</script>
<div class="slider-wrap">
  <input
    {id}
    class="slider"
    type="range"
    {min}
    {max}
    {step}
    {value}
    {disabled}
    aria-label={label}
    aria-labelledby={label ? undefined : labelledby}
    aria-describedby={describedby}
    style={`--fill:${percent}%`}
    oninput={event => onChange(Number(event.currentTarget.value))}
  />
  <output class="readout" for={id}>{value}{unit ? ` ${unit}` : ''}</output>
</div>
<style>
  .slider-wrap { display:inline-flex; align-items:center; gap:12px; width:200px; }
  .slider {
    -webkit-appearance:none;
    appearance:none;
    flex:1;
    min-width:0;
    height:4px;
    border-radius:999px;
    background:linear-gradient(90deg, var(--sideb-highlight, #d06c70) var(--fill), rgb(255 255 255 / 14%) var(--fill));
    cursor:pointer;
    outline:none;
  }
  .slider::-webkit-slider-thumb {
    -webkit-appearance:none;
    appearance:none;
    width:14px;
    height:14px;
    border-radius:50%;
    border:1px solid rgb(255 255 255 / 22%);
    background:#f7f7fa;
    box-shadow:0 1px 4px rgb(0 0 0 / 50%);
    transition:transform 120ms ease;
  }
  .slider::-webkit-slider-thumb:hover { transform:scale(1.12); }
  .slider:focus-visible { outline:2px solid var(--sideb-highlight, #d06c70); outline-offset:4px; }
  .slider:disabled { opacity:.4; cursor:default; }
  .readout {
    min-width:50px;
    box-sizing:border-box;
    white-space:nowrap;
    padding:3px 7px;
    border-radius:6px;
    background:rgb(255 255 255 / 6%);
    border:1px solid rgb(255 255 255 / 8%);
    color:#e6e6ec;
    font-size:12px;
    font-weight:500;
    font-variant-numeric:tabular-nums;
    text-align:center;
  }
</style>
