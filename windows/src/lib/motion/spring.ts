/**
 * Springs described like SwiftUI does (`response` in seconds, `damping` 0…1), as plain easings for CSS, Svelte
 * transitions and the Web Animations API. A damping under 1 goes past the target and comes back.
 */
export interface Spring { response: number; damping: number }

export const springs = {
  /** A control let go after a press: visible bounce. */
  press: { response: .34, damping: .42 },
  /** The selection of a group reaching its new place. Its front edge arrives first and the back one follows. */
  lead: { response: .28, damping: .82 },
  follow: { response: .44, damping: .82 },
  /** Panels and players, with the numbers macOS uses for them. */
  panel: { response: .38, damping: .9 },
  capsule: { response: .3, damping: .7 },
} as const satisfies Record<string, Spring>;

/** Seconds until what is left to travel is too small to see (0.2 %). */
const settle = ({ response, damping }: Spring) => Math.log(500) * response / (2 * Math.PI * damping);
export const springDuration = (spring: Spring) => Math.round(settle(spring) * 1000);

export function springEase(spring: Spring): (t: number) => number {
  const { response, damping } = spring, seconds = settle(spring), speed = 2 * Math.PI / response;
  const swing = speed * Math.sqrt(1 - damping * damping), fall = damping * speed;
  return t => {
    if (!(t > 0)) return 0;
    if (t >= 1) return 1;
    const time = t * seconds;
    return 1 - Math.exp(-fall * time) * (Math.cos(swing * time) + fall / swing * Math.sin(swing * time));
  };
}

/** `linear()` easing with enough points for the curve to look smooth. */
export function springLinear(spring: Spring, points = 48): string {
  const ease = springEase(spring);
  return `linear(${Array.from({ length: points + 1 }, (_, i) => +ease(i / points).toFixed(4)).join(', ')})`;
}

/** What macOS uses when navigation comes, goes or makes room. */
export const navigationEase = { duration: 420, css: 'cubic-bezier(.25, 1, .5, 1)', at: (t: number) => 1 - (1 - Math.min(1, Math.max(0, t))) ** 4 } as const;

/** Remembers the last selected position of a group and says to which side the next one is. */
export function selectionSide() {
  let last = -1;
  return (index: number): 'left' | 'right' => { const side = index < last ? 'left' : 'right'; last = index; return side; };
}
