<script lang="ts">
  /**
   * An item of any list. If it arrives while something scrolls, it first holds its place (`place`, or nothing when the
   * list already gives it a size) and is built when `hydration` says so. Every list wraps its items in this.
   */
  import { onMount, type Snippet } from 'svelte';
  import { hydration } from '$lib/scroll/hydration';
  let { children, place }: { children: Snippet; place?: Snippet } = $props();
  let ready = $state(!hydration.moving);
  onMount(() => ready ? undefined : hydration.enqueue(() => { ready = true; }));
</script>
{#if ready}{@render children()}{:else}{@render place?.()}{/if}
