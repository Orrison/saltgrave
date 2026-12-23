// Draws the Saltgrave app icon, a violet lamp core inside an amber ring, as 64 by 64 pixel art,
// then scales it to the sizes a web app manifest needs. Needs ImageMagick (`magick`).
//   node tools/make-icons.mjs
import { execFileSync } from 'node:child_process'
import { mkdirSync, writeFileSync, rmSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'

const SIZE = 64
const out = join(dirname(fileURLToPath(import.meta.url)), '..', 'web', 'icons')
mkdirSync(out, { recursive: true })

function pixel(px, py) {
  const x = ((px + 0.5) * 2) / SIZE - 1
  const y = ((py + 0.5) * 2) / SIZE - 1
  const far = Math.hypot(x, y)
  // The core: a diamond with four facets, a bright heart and a dark rim. It stays inside the
  // middle 60% of the icon so launchers that crop to a circle keep all of it.
  const d = Math.abs(x) / 0.34 + Math.abs(y) / 0.52
  if (d < 1) {
    if (d > 0.86) return [60, 20, 96]
    if (d < 0.26) return [255, 226, 255]
    const k = (x < 0 ? 1 : 0.72) * (y < 0 ? 1 : 0.8)
    return [196 * k, 96 * k, 255 * k]
  }
  if (far > 0.62 && far < 0.69) return [255, 180, 60]
  const glow = Math.max(0, 1 - far / 0.62)
  const fade = Math.max(0, 1 - far * 0.55)
  return [6 + 30 * glow, 22 * fade + 46 * glow, 30 * fade + 60 * glow]
}

const body = Buffer.alloc(SIZE * SIZE * 3)
for (let py = 0; py < SIZE; py++) {
  for (let px = 0; px < SIZE; px++) {
    pixel(px, py).forEach((v, i) => { body[(py * SIZE + px) * 3 + i] = Math.max(0, Math.min(255, Math.round(v))) })
  }
}
const ppm = join(out, 'icon.ppm')
writeFileSync(ppm, Buffer.concat([Buffer.from(`P6\n${SIZE} ${SIZE}\n255\n`), body]))
execFileSync('magick', [ppm, '-sample', '512x512', join(out, 'icon-512.png')])
execFileSync('magick', [ppm, '-sample', '192x192', join(out, 'icon-192.png')])
execFileSync('magick', [join(out, 'icon-512.png'), '-resize', '180x180', join(out, 'apple-touch-icon.png')])
rmSync(ppm)
