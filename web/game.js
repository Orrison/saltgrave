// The browser half of Saltgrave. The game itself is saltgrave.wasm, compiled from Blood.
// This file shows its frames on a canvas, passes it the keyboard and mouse, and turns the
// events it reports into sound.

const W = 320
const H = 200

// Must match the KEY_* constants in world.blood.
const KEYS = {
  KeyW: 1, ArrowUp: 1,
  KeyS: 2, ArrowDown: 2,
  KeyA: 4,
  KeyD: 8,
  ArrowLeft: 16, KeyQ: 16,
  ArrowRight: 32, KeyE: 32,
  Space: 64,
}
const FIRE = 64
const MOUSE_TURN = 0.0026

// Must match the EV_* constants in world.blood: [flag, wave, start Hz, end Hz, seconds, volume].
const SOUNDS = [
  [1, 'sawtooth', 520, 90, 0.16, 0.2],
  [2, 'square', 140, 140, 0.04, 0.08],
  [4, 'triangle', 180, 60, 0.08, 0.1],
  [8, 'square', 300, 160, 0.09, 0.14],
  [16, 'sawtooth', 240, 40, 0.45, 0.2],
  [32, 'sawtooth', 110, 55, 0.25, 0.25],
  [64, 'triangle', 500, 900, 0.14, 0.16],
  [128, 'sine', 620, 1240, 0.4, 0.22],
  [256, 'sawtooth', 60, 120, 0.9, 0.22],
  [512, 'sine', 180, 120, 0.3, 0.12],
  [1024, 'sine', 900, 420, 0.18, 0.1],
  [2048, 'sine', 440, 1320, 1.2, 0.25],
  [4096, 'sawtooth', 200, 30, 1.2, 0.25],
]

const canvas = document.getElementById('view')
const card = document.getElementById('card')
const blurb = document.getElementById('blurb')
const go = document.getElementById('go')
const ctx = canvas.getContext('2d')

// Compiling while the file streams in is fastest, but it needs the host to label the file
// as application/wasm. Hosts that do not get the slower path, which works everywhere.
async function loadGame() {
  try {
    return await WebAssembly.instantiateStreaming(fetch('saltgrave.wasm'), {})
  } catch {
    const bytes = await (await fetch('saltgrave.wasm')).arrayBuffer()
    return WebAssembly.instantiate(bytes, {})
  }
}

const { instance } = await loadGame()
const wasm = instance.exports
if (typeof wasm.__wasm_call_ctors === 'function') wasm.__wasm_call_ctors()

const fb = wasm.blood_alloc(W * H * 4, 16) >>> 0
if (fb === 0) throw new Error('Saltgrave could not allocate its frame buffer')

let game = wasm.sg_open()
let image = null
let keys = 0
let turn = 0
let playing = false
let last = 0
let audio = null

function beep([, wave, from, to, seconds, volume]) {
  if (!audio) return
  const now = audio.currentTime
  const osc = audio.createOscillator()
  const gain = audio.createGain()
  osc.type = wave
  osc.frequency.setValueAtTime(from, now)
  osc.frequency.exponentialRampToValueAtTime(to, now + seconds)
  gain.gain.setValueAtTime(volume, now)
  gain.gain.exponentialRampToValueAtTime(0.001, now + seconds)
  osc.connect(gain).connect(audio.destination)
  osc.start(now)
  osc.stop(now + seconds)
}

function show() {
  wasm.sg_frame(game, fb, W * H)
  // Growing the wasm memory replaces its buffer, so the view over it is rebuilt when stale.
  if (!image || image.data.buffer !== wasm.memory.buffer) {
    image = new ImageData(new Uint8ClampedArray(wasm.memory.buffer, fb, W * H * 4), W, H)
  }
  ctx.putImageData(image, 0, 0)
}

function pause(title, button) {
  playing = false
  keys = 0
  blurb.textContent = title
  go.textContent = button
  card.hidden = false
  if (document.pointerLockElement) document.exitPointerLock()
}

function frame(now) {
  if (!playing) return
  const dt = Math.min(0.05, (now - last) / 1000)
  last = now
  const events = wasm.sg_tick(game, dt, keys, turn) >>> 0
  turn = 0
  for (const sound of SOUNDS) if (events & sound[0]) beep(sound)
  show()
  const phase = wasm.sg_stat(game, 0)
  if (phase === 1) return pause('The mine keeps you. The husks close in and the water goes dark.', 'Dive again')
  if (phase === 2) return pause('The lift hums awake and carries you up into daylight. You made it out.', 'Dive again')
  requestAnimationFrame(frame)
}

function start() {
  if (wasm.sg_stat(game, 0) !== 0) {
    wasm.sg_close(game)
    game = wasm.sg_open()
  }
  audio ??= new AudioContext()
  audio.resume()
  card.hidden = true
  playing = true
  last = performance.now()
  canvas.requestPointerLock?.()
  requestAnimationFrame(frame)
}

go.addEventListener('click', start)

canvas.addEventListener('mousedown', () => {
  if (!playing) return
  if (document.pointerLockElement !== canvas) canvas.requestPointerLock?.()
  keys |= FIRE
})
addEventListener('mouseup', () => { keys &= ~FIRE })
addEventListener('mousemove', (e) => {
  if (playing && document.pointerLockElement === canvas) turn += e.movementX * MOUSE_TURN
})
addEventListener('keydown', (e) => {
  if (e.code === 'Escape' && playing) return pause('Paused.', 'Resume')
  const bit = KEYS[e.code]
  if (!bit || !playing) return
  keys |= bit
  e.preventDefault()
})
addEventListener('keyup', (e) => {
  const bit = KEYS[e.code]
  if (bit) keys &= ~bit
})
addEventListener('blur', () => { keys = 0 })

// Touch: a finger that lands on the left half steers the diver like a thumbstick, and one on
// the right half turns the view as it drags or fires a flare if it lifts without dragging.
const STICK_DEADZONE = 14
const TOUCH_TURN = 0.008
const MOVE_KEYS = 1 | 2 | 4 | 8
const fingers = new Map()

canvas.addEventListener('pointerdown', (e) => {
  if (e.pointerType !== 'touch' || !playing) return
  const box = canvas.getBoundingClientRect()
  const stick = e.clientX - box.left < box.width / 2
  fingers.set(e.pointerId, { stick, x: e.clientX, y: e.clientY, dragged: false })
  canvas.setPointerCapture?.(e.pointerId)
  e.preventDefault()
})
canvas.addEventListener('pointermove', (e) => {
  const finger = fingers.get(e.pointerId)
  if (!finger) return
  const dx = e.clientX - finger.x
  const dy = e.clientY - finger.y
  if (finger.stick) {
    keys &= ~MOVE_KEYS
    if (dy < -STICK_DEADZONE) keys |= 1
    if (dy > STICK_DEADZONE) keys |= 2
    if (dx < -STICK_DEADZONE) keys |= 4
    if (dx > STICK_DEADZONE) keys |= 8
    return
  }
  if (Math.abs(dx) > 2) finger.dragged = true
  turn += dx * TOUCH_TURN
  finger.x = e.clientX
})
function lift(e) {
  const finger = fingers.get(e.pointerId)
  if (!finger) return
  fingers.delete(e.pointerId)
  if (finger.stick) {
    keys &= ~MOVE_KEYS
  } else if (!finger.dragged && e.type === 'pointerup') {
    keys |= FIRE
    setTimeout(() => { keys &= ~FIRE }, 80)
  }
}
canvas.addEventListener('pointerup', lift)
canvas.addEventListener('pointercancel', lift)

show()

// The service worker keeps a copy of the game so an installed Saltgrave opens offline.
if ('serviceWorker' in navigator) navigator.serviceWorker.register('sw.js')

// Lets automated checks drive the game without a keyboard.
window.saltgrave = { wasm, game: () => game, show }
