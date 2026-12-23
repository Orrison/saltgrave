// Turns the painted pictures in art/ into art_data.blood, which the game compiles in, so
// saltgrave.wasm stays the only file the page needs. Each picture is shrunk to the size the game
// draws it at, cut to fully see-through or fully solid pixels, reduced to at most 255 colours,
// then packed and deflated into a base64 string. Needs Node and ImageMagick (`magick`).
//
//   node tools/import-art.mjs

import { execFileSync } from 'node:child_process'
import { writeFileSync } from 'node:fs'
import { deflateRawSync } from 'node:zlib'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = join(dirname(fileURLToPath(import.meta.url)), '..')
const art = (name) => join(root, 'art', name)

// The pictures. `frames` are crop rectangles [x, y, w, h] in the source; every frame of a
// picture is cut to the same box so they stay aligned. `size` is the box the frames are shrunk
// to fit, and `anchor` where they sit in it.
const PICTURES = [
  {
    name: 'CASTER',
    about: 'The flare caster in the diver\'s gloved hand, seen from behind. The first frame is loaded; the second has an empty chamber.',
    file: 'caster.png',
    frames: [[0, 0, 1536, 1024]],
    size: [150, 130],
    anchor: 'fit',
    // The glowing window on top of the breech, in source pixels: dimmed for the empty frame.
    window: [905, 345, 80],
    // The middle of the muzzle and a point further down the barrel's axis, in source pixels.
    muzzle: [415, 195],
    breech: [760, 360],
  },
  {
    name: 'HUSK',
    about: 'The salt husk walking: two frames, feet on the bottom row.',
    file: 'husk.png',
    frames: [[0, 0, 887, 887], [887, 0, 887, 887]],
    size: [128, 128],
    anchor: 'bottom',
  },
  {
    name: 'WISP',
    about: 'The brine wisp drifting: two frames with its tendrils swaying.',
    file: 'wisp.png',
    frames: [[0, 0, 887, 887], [887, 0, 887, 887]],
    size: [128, 128],
    anchor: 'center',
  },
  {
    name: 'CLUTCH',
    about: 'The lye clutch waddling: two frames.',
    file: 'clutch.png',
    frames: [[0, 0, 887, 887], [887, 0, 887, 887]],
    size: [128, 128],
    anchor: 'bottom',
  },
  {
    name: 'WARDEN',
    about: 'The shellback warden: its shell from the front, then its bare back: two frames.',
    file: 'warden.png',
    frames: [[0, 0, 887, 887], [887, 0, 887, 887]],
    size: [128, 128],
    anchor: 'bottom',
  },
  {
    name: 'FALSECORE',
    about: 'The false core unfolded: two frames.',
    file: 'falsecore.png',
    frames: [[0, 0, 887, 887], [887, 0, 887, 887]],
    size: [128, 128],
    anchor: 'bottom',
  },
  {
    name: 'LEECH',
    about: 'The tide leech: a ripple while it swims, then reared up: two frames.',
    file: 'leech.png',
    frames: [[0, 0, 887, 887], [887, 0, 887, 887]],
    size: [128, 128],
    anchor: 'bottom',
  },
  {
    name: 'MAW',
    about: 'The undertow maw, roots on the bottom row: two frames.',
    file: 'maw.png',
    frames: [[0, 0, 887, 887], [887, 0, 887, 887]],
    size: [128, 128],
    anchor: 'bottom',
  },
  {
    name: 'CHOIR',
    about: 'The hollow choir drifting: two frames.',
    file: 'choir.png',
    frames: [[0, 0, 887, 887], [887, 0, 887, 887]],
    size: [128, 128],
    anchor: 'center',
  },
  {
    name: 'MITE',
    about: 'A lye mite scuttling: two frames.',
    file: 'mite.png',
    frames: [[0, 0, 1086, 724], [1086, 0, 1086, 724]],
    size: [128, 128],
    anchor: 'bottom',
  },
  {
    name: 'FLARES',
    about: 'A bundle of spare flares, standing on the floor.',
    file: 'flares.png',
    frames: [[0, 0, 512, 512]],
    size: [128, 128],
    anchor: 'bottom',
  },
  {
    name: 'TANK',
    about: 'An air tank, standing on the floor.',
    file: 'tank.png',
    frames: [[0, 0, 512, 512]],
    size: [128, 128],
    anchor: 'bottom',
  },
  {
    name: 'CORE',
    about: 'A lamp core in its cage: two frames, the second glowing brighter.',
    file: 'core.png',
    frames: [[0, 0, 512, 512], [512, 0, 512, 512]],
    size: [128, 128],
    anchor: 'center',
  },
  {
    name: 'BEACON',
    about: 'The rope down the exit shaft with its lantern: two frames, the second glowing brighter.',
    file: 'beacon.png',
    frames: [[0, 0, 512, 512], [512, 0, 512, 512]],
    size: [128, 128],
    anchor: 'bottom',
  },
  // The player's view: each already at the size it is shown, from tools/art/process.py.
  {
    name: 'GEM',
    about: 'A lamp core on the gauges: two frames, held and then still missing.',
    file: 'gem.png',
    frames: [[0, 0, 11, 19], [11, 0, 11, 19]],
    size: [11, 19],
    anchor: 'fit',
  },
  {
    name: 'SHELL',
    about: 'A flare on the gauges: two frames, the second for when none are left.',
    file: 'shell.png',
    frames: [[0, 0, 10, 19], [10, 0, 10, 19]],
    size: [10, 19],
    anchor: 'fit',
  },
  {
    name: 'GAUGE',
    about: 'The empty frame of the health bar.',
    file: 'gauge.png',
    frames: [[0, 0, 72, 14]],
    size: [72, 14],
    anchor: 'fit',
  },
  // Walls, floor and roof: each already 64 pixels square and tiling, from tools/art/process.py.
  ...['salt', 'timber', 'bulkhead', 'vein', 'floor', 'roof', 'shaft'].map((name) => ({
    name: name.toUpperCase(),
    about: `The ${name} picture for walls, floor or roof: one 64 pixel tile.`,
    file: `${name}.png`,
    frames: [[0, 0, 64, 64]],
    size: [64, 64],
    anchor: 'fit',
  })),
]

function magick(args, binary = false) {
  return execFileSync('magick', args, { maxBuffer: 1 << 28, encoding: binary ? 'buffer' : 'utf8' })
}

// The box around a frame's solid pixels, in source coordinates.
function solidBox(file, [x, y, w, h]) {
  const box = magick(['-quiet', file, '-crop', `${w}x${h}+${x}+${y}`, '+repage', '-alpha', 'extract', '-threshold', '50%', '-format', '%@', 'info:'])
  const [, bw, bh, bx, by] = box.match(/(\d+)x(\d+)\+(\d+)\+(\d+)/).map(Number)
  // A wholly solid frame, such as a wall tile, has nothing to trim and measures as empty.
  if (bw === 0) return { x0: x, y0: y, x1: x + w, y1: y + h, ox: x, oy: y }
  return { x0: x + bx, y0: y + by, x1: x + bx + bw, y1: y + by + bh, ox: x, oy: y }
}

// Median cut: splits the colours into at most `count` boxes and averages each one.
function palette(colours, count) {
  const boxes = [colours]
  while (boxes.length < count) {
    let pick = -1
    let widest = 0
    let channel = 0
    for (let i = 0; i < boxes.length; i++) {
      if (boxes[i].length < 2) continue
      for (let c = 0; c < 3; c++) {
        let lo = 255
        let hi = 0
        for (const p of boxes[i]) { lo = Math.min(lo, p[c]); hi = Math.max(hi, p[c]) }
        // Weighting by size spends colours where there are many pixels.
        const score = (hi - lo) * Math.sqrt(boxes[i].length)
        if (score > widest) { widest = score; pick = i; channel = c }
      }
    }
    if (pick < 0) break
    const box = boxes[pick].sort((a, b) => a[channel] - b[channel])
    const half = box.length >> 1
    boxes.splice(pick, 1, box.slice(0, half), box.slice(half))
  }
  return boxes.map((box) => [0, 1, 2].map((c) => Math.round(box.reduce((sum, p) => sum + p[c], 0) / box.length)))
}

function nearest(pal, r, g, b) {
  let best = 0
  let bestD = Infinity
  for (let i = 0; i < pal.length; i++) {
    const [pr, pg, pb] = pal[i]
    const d = (pr - r) ** 2 * 3 + (pg - g) ** 2 * 4 + (pb - b) ** 2 * 2
    if (d < bestD) { bestD = d; best = i }
  }
  return best
}

function importPicture(pic) {
  const file = art(pic.file)
  const boxes = pic.frames.map((f) => solidBox(file, f))
  // One box size for every frame, measured from each frame's own corner.
  const left = Math.min(...boxes.map((b) => b.x0 - b.ox))
  const top = Math.min(...boxes.map((b) => b.y0 - b.oy))
  const right = Math.max(...boxes.map((b) => b.x1 - b.ox))
  const bottom = Math.max(...boxes.map((b) => b.y1 - b.oy))
  const cw = right - left
  const ch = bottom - top
  const [bw, bh] = pic.size
  const scale = Math.min(bw / cw, bh / ch)
  const sw = Math.round(cw * scale)
  const sh = Math.round(ch * scale)
  const [w, h] = pic.anchor === 'fit' ? [sw, sh] : [bw, bh]
  const gravity = pic.anchor === 'bottom' ? 'south' : 'center'
  const frames = pic.frames.map(([fx, fy]) => magick([
    file, '-crop', `${cw}x${ch}+${fx + left}+${fy + top}`, '+repage',
    '-filter', 'Lanczos', '-resize', `${sw}x${sh}!`,
    '-channel', 'A', '-threshold', '50%', '+channel',
    '-background', 'none', '-gravity', gravity, '-extent', `${w}x${h}`,
    '-depth', '8', 'rgba:-',
  ], true))
  // Source pixel (x, y) of the first frame lands here in the picture.
  const place = ([x, y]) => [(x - left) * scale + (w - sw) / 2, (y - top) * scale + (pic.anchor === 'bottom' ? h - sh : (h - sh) / 2)]
  const extra = {}
  if (pic.window) {
    // The second frame is the same caster with its chamber empty: the window's glow goes dark.
    const [cx, cy] = place(pic.window)
    const r = pic.window[2] * scale
    const empty = Buffer.from(frames[0])
    for (let y = 0; y < h; y++) {
      for (let x = 0; x < w; x++) {
        if ((x + 0.5 - cx) ** 2 + (y + 0.5 - cy) ** 2 > r * r) continue
        const i = (y * w + x) * 4
        const [pr, pg, pb] = empty.subarray(i, i + 3)
        if (pr > 70 && pr > pb + 25) {
          const k = (pr + pg) / 510
          empty[i] = 30 + k * 40
          empty[i + 1] = 22 + k * 28
          empty[i + 2] = 20 + k * 26
        }
      }
    }
    frames.push(empty)
    const [mx, my] = place(pic.muzzle)
    const [bx, by] = place(pic.breech)
    const len = Math.hypot(bx - mx, by - my)
    Object.assign(extra, { MUZZLE_X: mx, MUZZLE_Y: my, AXIS_X: (bx - mx) / len, AXIS_Y: (by - my) / len })
  }
  const colours = []
  for (const f of frames) {
    for (let i = 0; i < f.length; i += 4) if (f[i + 3] >= 128) colours.push([f[i], f[i + 1], f[i + 2]])
  }
  const pal = palette(colours, 255)
  const cache = new Map()
  const bytes = [w & 255, w >> 8, h & 255, h >> 8, frames.length, pal.length, ...pal.flat()]
  for (const f of frames) {
    for (let i = 0; i < f.length; i += 4) {
      if (f[i + 3] < 128) { bytes.push(0); continue }
      const key = (f[i] << 16) | (f[i + 1] << 8) | f[i + 2]
      if (!cache.has(key)) cache.set(key, nearest(pal, f[i], f[i + 1], f[i + 2]) + 1)
      bytes.push(cache.get(key))
    }
  }
  const packed = deflateRawSync(Buffer.from(bytes), { level: 9 }).toString('base64')
  return { pic, w, h, frames: frames.length, packed, extra }
}

const out = [
  '/// The painted pictures, packed by tools/import-art.mjs from the files in art/. Do not edit:',
  '/// change the pictures or the tool and run `node tools/import-art.mjs` again.',
  'namespace saltgrave',
  '',
]
for (const pic of PICTURES) {
  const { w, h, frames, packed, extra } = importPicture(pic)
  out.push(`/// ${pic.about}`)
  out.push(`pub const ${pic.name}_W: u64 = ${w}`)
  out.push(`pub const ${pic.name}_H: u64 = ${h}`)
  for (const [key, value] of Object.entries(extra)) out.push(`pub const ${pic.name}_${key}: f32 = ${value.toFixed(3)}`)
  out.push(`/// ${frames} frames of ${w} by ${h} pixels, packed.`)
  out.push(`pub fn ${pic.name.toLowerCase()}_packed() -> str {`)
  out.push(`    "${packed}"`)
  out.push('}')
  out.push('')
  console.log(`${pic.name}: ${w}x${h}, ${frames} frames, ${packed.length} characters`)
}
writeFileSync(join(root, 'art_data.blood'), out.join('\n'))
