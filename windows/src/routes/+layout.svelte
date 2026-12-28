<script lang="ts">
  import "$lib/styles/fonts.css";
  import "$lib/styles/tokens.css";
  import "$lib/styles/glass.css";
  import "$lib/styles/motion.css";
  import { installFluidMotion } from "$lib/motion/fluidMotion";
  import { installLiquidGlass } from "$lib/glass/liquidGlass";
  import { onMount, type Snippet } from "svelte";

  let { children }: { children: Snippet } = $props();
  onMount(installFluidMotion);
  onMount(installLiquidGlass);
</script>

{@render children()}
