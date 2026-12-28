/**
 * Liquid Glass lens as data for an SVG filter (no DOM here).
 *
 * The surface is flat in the middle and curves down near its outline, so the pixels along the edge show what is behind
 * from further inside, and a thin outer ring pulls in a little from outside. Lens profile and brightness curve ported
 * from rust-glass by Mohammad Amara (`glass.wgsl`, MIT OR Apache-2.0); see THIRD_PARTY_NOTICES.md.
 */

export interface GlassMaterial {
  /** Bend towards the middle at the outline, and how far inside it runs out (px). */
  inner: number;
  innerHeight: number;
  /** Opposite, thinner bend right at the outline (px). */
  outer: number;
  outerHeight: number;
  blur: number;
  /** Brightness that black and white turn into, and how fast it rises from black. */
  low: number;
  high: number;
  slope: number;
  /** Colour kept, and how fast it fades as the glass gets lighter: a lime or cyan cover would drown white text. */
  saturation: number;
  fade: number;
  /** Light caught by the rim: plain white, how thick its line is (px), and how much brighter the mirrored cover gets there. */
  shine: number;
  rim: number;
  reflection: number;
}
export type GlassShape = 'capsule' | 'panel' | 'sheet';
/** The bend sized for the playback bar, shrunk with the shape so the small round buttons keep a clear middle. */
export function materialFor(material: GlassMaterial, height: number): GlassMaterial {
  const fit = Math.min(1, height / 2 / material.innerHeight);
  return { ...material, inner: material.inner * fit, innerHeight: material.innerHeight * fit };
}

const clamp = (value: number, low: number, high: number) => Math.min(high, Math.max(low, value));

/** Quarter circle bevel: 1 at the outline, falling steeply to 0 where the curved part ends. */
function bevel(t: number): number {
  const u = 1 - clamp(t, 0, 1);
  return 1 - Math.sqrt(Math.max(1 - u * u, 0));
}

/** Shift along the outward normal, `depth` px inside the outline. Negative looks towards the middle. */
export function bend(material: GlassMaterial, depth: number): number {
  return material.outer * bevel(depth / material.outerHeight) - material.inner * bevel(depth / material.innerHeight);
}

/** Light comes from above, a little to the left, and leaves by the opposite side, so the rim fades towards the ends. */
const LIGHT = [-.26, -.966];
/** Light on the rim, 0…1: a line of `rim` px on the outline and a soft glow that dies a few px inside. */
export function rimLight(depth: number, nx: number, ny: number, rim: number): number {
  const facing = nx * LIGHT[0] + ny * LIGHT[1];
  const direction = .12 + .88 * (facing > 0 ? facing : -.75 * facing) ** 1.6;
  return direction * Math.min(1, Math.exp(-((Math.max(depth - rim / 2, 0) / rim) ** 2)) + .22 * clamp(1 - depth / 9, 0, 1) ** 2);
}

/** `feDisplacementMap` scale: full range of the map, so 0…255 covers the strongest shift both ways. */
export const displacementScale = (material: GlassMaterial) => Math.max(1, 2.08 * (material.inner - material.outer));

/** Window into the map of a rounded rectangle of `shapeWidth` × `shapeHeight`. */
export interface MapSource { shapeWidth: number; shapeHeight: number; x: number; y: number; width: number; height: number }
export interface MapPiece { source: MapSource; x: number; y: number; width: number; height: number }

/**
 * Splits the map of a shape so that resizing only stretches pieces where nothing changes along them: a capsule is two
 * caps and a middle, a panel four corners and four edges around a flat centre. Later pieces go on top. Shapes too
 * small to split use one whole map.
 */
export function mapPieces(width: number, height: number, radius: number, material: GlassMaterial): MapPiece[] {
  const edge = Math.ceil(Math.max(radius, material.innerHeight));
  const splitX = width > 2 * edge + 2, splitY = height > 2 * edge + 2;
  const long = 4 * edge, middle = 2 * edge - 1, far = 3 * edge;
  if (splitX && splitY) {
    const cut = (x: number, y: number, w: number, h: number): MapSource => ({ shapeWidth: long, shapeHeight: long, x, y, width: w, height: h });
    const right = width - edge, bottom = height - edge;
    return [
      { source: cut(middle, 0, 2, edge), x: edge, y: 0, width: width - 2 * edge, height: edge },
      { source: cut(middle, far, 2, edge), x: edge, y: bottom, width: width - 2 * edge, height: edge },
      { source: cut(0, middle, edge, 2), x: 0, y: edge, width: edge, height: height - 2 * edge },
      { source: cut(far, middle, edge, 2), x: right, y: edge, width: edge, height: height - 2 * edge },
      { source: cut(0, 0, edge, edge), x: 0, y: 0, width: edge, height: edge },
      { source: cut(far, 0, edge, edge), x: right, y: 0, width: edge, height: edge },
      { source: cut(0, far, edge, edge), x: 0, y: bottom, width: edge, height: edge },
      { source: cut(far, far, edge, edge), x: right, y: bottom, width: edge, height: edge },
    ];
  }
  if (splitX) {
    const cut = (x: number, w: number): MapSource => ({ shapeWidth: long, shapeHeight: height, x, y: 0, width: w, height });
    return [
      { source: cut(middle, 2), x: 0, y: 0, width, height },
      { source: cut(0, edge), x: 0, y: 0, width: edge, height },
      { source: cut(far, edge), x: width - edge, y: 0, width: edge, height },
    ];
  }
  return [{ source: { shapeWidth: width, shapeHeight: height, x: 0, y: 0, width, height }, x: 0, y: 0, width, height }];
}

/** Depth inside a rounded rectangle (0 at the outline) and its outward normal, from the centre. */
function outline(px: number, py: number, halfWidth: number, halfHeight: number, radius: number): [number, number, number] {
  const sx = px < 0 ? -1 : 1, sy = py < 0 ? -1 : 1;
  const qx = Math.abs(px) - (halfWidth - radius), qy = Math.abs(py) - (halfHeight - radius);
  if (qx > 0 && qy > 0) {
    const length = Math.hypot(qx, qy);
    return [Math.max(radius - length, 0), sx * qx / length, sy * qy / length];
  }
  return qx > qy ? [Math.max(radius - qx, 0), sx, 0] : [Math.max(radius - qy, 0), 0, sy];
}

/** RGBA pixels of a piece, `density` per px: red is the horizontal shift and green the vertical one (128 is none), blue the light on the rim. */
export function mapPixels(source: MapSource, radius: number, material: GlassMaterial, density = 2) {
  const columns = Math.max(1, Math.round(source.width * density)), rows = Math.max(1, Math.round(source.height * density));
  const pixels = new Uint8ClampedArray(columns * rows * 4), scale = displacementScale(material);
  for (let row = 0, i = 0; row < rows; row++) for (let column = 0; column < columns; column++, i += 4) {
    const x = source.x + (column + .5) * source.width / columns, y = source.y + (row + .5) * source.height / rows;
    const [depth, nx, ny] = outline(x - source.shapeWidth / 2, y - source.shapeHeight / 2, source.shapeWidth / 2, source.shapeHeight / 2, radius);
    const shift = bend(material, depth) / scale;
    pixels[i] = 255 * (.5 + nx * shift);
    pixels[i + 1] = 255 * (.5 + ny * shift);
    pixels[i + 2] = 255 * rimLight(depth, nx, ny, material.rim);
    pixels[i + 3] = 255;
  }
  return { columns, rows, pixels };
}

/** Brightness of the glass over a backdrop of brightness `l` (0…1): rises from `low` and flattens out towards `high`. */
export function glassTone({ low, high, slope }: GlassMaterial, l: number): number {
  const range = Math.max(high - low, .001);
  if (slope < range) return low + slope * l + (range - slope) * l * l;
  const ratio = slope / range;
  return low + slope * l / Math.cbrt(1 + (ratio ** 3 - 1) * l ** 3);
}
