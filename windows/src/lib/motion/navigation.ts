/**
 * Motion of the shell when the sidebar folds, hides or comes back, and when the side player takes room. The new layout is
 * applied at once and each part travels from where it was, so the page is measured and drawn a single time.
 */
import { interfaceZoom } from '$lib/appearance/zoom';
import { navigationEase, springDuration, springLinear, springs } from './spring';

const MOVING = '.content-column, .player-bar, .topnav [data-floating]';
const timing: KeyframeAnimationOptions = { duration: navigationEase.duration, easing: navigationEase.css };
/** The bar is centred, so its middle is what moves; everything else is read from its left edge. */
const place = (node: Element) => { const box = node.getBoundingClientRect(); return node.matches('.player-bar') ? box.left + box.width / 2 : box.left; };

/** Remembers the shell before the change. Call the answer once the new layout is in the document. */
export function captureShell(frame: HTMLElement): () => void {
  if (!frame.animate) return () => {};
  const before = new Map([...frame.querySelectorAll(MOVING)].map(node => [node, place(node)]));
  const sidebar = frame.querySelector<HTMLElement>('.sidebar-host aside'), box = sidebar?.getBoundingClientRect();
  const hadSidebar = !!box?.width, zoom = interfaceZoom(frame);
  // The hidden column leaves the layout at once; a copy of it is what slides out.
  const ghost = hadSidebar ? sidebar!.cloneNode(true) as HTMLElement : null;
  const offsets = hadSidebar ? [...sidebar!.querySelectorAll('*')].flatMap((node, i) => node.scrollTop ? [[i, node.scrollTop] as const] : []) : [];

  return () => {
    for (const node of frame.querySelectorAll<HTMLElement>(MOVING)) {
      const from = before.get(node);
      if (from === undefined) {
        node.animate({ opacity: ['0', '1'], scale: ['.7', '1'] }, { duration: springDuration(springs.capsule), easing: springLinear(springs.capsule) });
      } else {
        const travelled = (from - place(node)) / zoom;
        if (Math.abs(travelled) > .5) node.animate({ translate: [`${travelled}px 0`, '0 0'] }, timing);
      }
    }
    const now = sidebar?.getBoundingClientRect().width ?? 0;
    if (!hadSidebar && now) sidebar!.animate({ translate: ['calc(-100% - 12px) 0', '0 0'] }, timing);
    if (!ghost || now) return;
    ghost.inert = true;
    ghost.setAttribute('aria-hidden', 'true');
    ghost.style.cssText += `;position:fixed;z-index:101;margin:0;left:${box!.left / zoom}px;top:${box!.top / zoom}px;width:${box!.width / zoom}px;min-width:0;height:${box!.height / zoom}px`;
    frame.append(ghost);
    const nodes = ghost.querySelectorAll('*');
    for (const [i, top] of offsets) if (nodes[i]) nodes[i].scrollTop = top;
    ghost.animate({ translate: ['0 0', 'calc(-100% - 12px) 0'] }, timing).finished.catch(() => {}).then(() => ghost.remove());
  };
}
