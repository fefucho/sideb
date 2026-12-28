import { writable } from 'svelte/store';

export interface RailState { leading: boolean; trailing: boolean; label: string }

/**
 * Link between a card row and its title line. `HorizontalNavigation` publishes what is left on each side and how to
 * move; `SectionHeading` draws the ‹ › with it, so the arrows never sit on top of the covers (GEN-06).
 */
export function createRail() {
  const state = writable<RailState>({ leading: false, trailing: false, label: '' });
  let mover: ((direction: -1 | 1) => void) | null = null;
  return {
    subscribe: state.subscribe,
    publish: (value: RailState) => state.set(value),
    attach(move: (direction: -1 | 1) => void) {
      mover = move;
      return () => { if (mover === move) { mover = null; state.set({ leading: false, trailing: false, label: '' }); } };
    },
    move: (direction: -1 | 1) => mover?.(direction),
  };
}
export type RailControls = ReturnType<typeof createRail>;
