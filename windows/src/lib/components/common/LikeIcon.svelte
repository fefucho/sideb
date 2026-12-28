<script lang="ts">
  /** Un solo dibujo para «Me gusta» en toda la app: contorno vacío sin marcar, relleno rojo claro marcado (GEN-09). */
  let { filled = false, size = 16 }: { filled?: boolean; size?: number } = $props();
</script>

<svg class="like-icon" class:filled viewBox="2 1.68 20 20" width={size} height={size} aria-hidden="true" focusable="false">
  <path d="M20.8 8.7c0 4.2-6.4 9.1-8.8 11-2.4-1.9-8.8-6.8-8.8-11a4.9 4.9 0 0 1 8.8-3.1 4.9 4.9 0 0 1 8.8 3.1Z" />
</svg>

<style>
  svg { display: block; flex: none; fill: none; stroke: currentColor; stroke-width: 1.7; stroke-linecap: round; stroke-linejoin: round; }
  .filled { color: var(--sideb-highlight); fill: currentColor; }
</style>
