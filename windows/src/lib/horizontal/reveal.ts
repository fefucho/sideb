/** Brings the selected tab or filter of a row into view, clear of the fading arrows. Moves only the row, never the page. */
export function revealSelected(row: HTMLElement | null | undefined, edge = 72): void {
  const item = row?.querySelector<HTMLElement>('[aria-pressed="true"]');
  if (!row || !item || row.scrollWidth <= row.clientWidth) return;
  const view = row.getBoundingClientRect(), box = item.getBoundingClientRect();
  if (box.left < view.left + edge) row.scrollLeft -= view.left + edge - box.left;
  else if (box.right > view.right - edge) row.scrollLeft += box.right - view.right + edge;
}
