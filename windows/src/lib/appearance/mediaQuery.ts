import { readable } from 'svelte/store';

/** Live answer of a media query as a store; false where there is no window. */
export const mediaQuery = (query: string) => readable(false, set => {
  const list = globalThis.matchMedia?.(query);
  if (!list) return;
  const sync = () => set(list.matches);
  sync();
  list.addEventListener('change', sync);
  return () => list.removeEventListener('change', sync);
});
