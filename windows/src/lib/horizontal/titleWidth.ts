let context: CanvasRenderingContext2D | null | undefined;
let widths = new Map<string, number>();
/** Rendered width of a card title. Without canvas every title counts as long, so nothing is ever cut. */
export function titleWidth(title: string): number {
  const known = widths.get(title);
  if (known !== undefined) return known;
  if (context === undefined) {
    context = typeof document === 'undefined' ? null : document.createElement('canvas').getContext?.('2d') ?? null;
    if (context) context.font = `600 14px ${getComputedStyle(document.body).fontFamily}`;
  }
  if (!context) return Infinity;
  if (widths.size > 4000) widths.clear();
  const width = context.measureText(title).width;
  widths.set(title, width);
  return width;
}
/** The app font can arrive after the first measure. */
export function resetTitleWidths() { context = undefined; widths = new Map(); }
