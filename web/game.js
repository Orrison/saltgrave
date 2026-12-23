// The browser half of Saltgrave. The game itself is saltgrave.wasm, compiled from Blood.
// This file shows its frames on a canvas, passes it the keyboard, mouse and touch, plays the
// music and the sounds for the events it reports, and runs the menu: instructions for the
// device it is on, installing, and reloading into a newer build.

const W = 320
const H = 200
// CI replaces this with the commit it builds.
const VERSION = 'dev'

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

// Must match the EV_* constants in world.blood: [flag, file in sound/, volume].
const SOUNDS = [
  [1, 'fire', 0.75],
  [2, 'dry', 0.8],
  [4, 'impact', 0.7],
  [8, 'mob-hit', 0.8],
  [16, 'mob-down', 0.8],
  [32, 'hurt', 0.8],
  [64, 'pickup', 0.8],
  [128, 'core', 0.8],
  [256, 'door', 0.9],
  [512, 'wake', 0.9],
  [1024, 'bolt', 0.7],
  [2048, 'win', 0.9],
  [4096, 'death', 0.9],
]
// music.mp3 holds the 16-bar loop at 70 beats a minute with half a second of wrapped sound on
// each side, so it loops between these points whatever silence the encoder added.
const MUSIC_PAD = 0.5
const MUSIC_LOOP = (16 * 4 * 60) / 70
const MUSIC_VOLUME = 0.55

const $ = (id) => document.getElementById(id)
const canvas = $('view')
const card = $('card')
const blurb = $('blurb')
const go = $('go')
const help = $('help')
const ctx = canvas.getContext('2d')

// What the game is running on: a phone or tablet held in the hand, or a computer.
const ua = navigator.userAgent
const ios = /iPhone|iPad|iPod/.test(ua) || (/Macintosh/.test(ua) && navigator.maxTouchPoints > 1)
const android = /Android/.test(ua)
const handheld = ios || android || (matchMedia('(pointer: coarse)').matches && !matchMedia('(any-pointer: fine)').matches)
const device = handheld ? 'mobile' : 'computer'
document.documentElement.dataset.device = device
const installed = matchMedia('(display-mode: standalone), (display-mode: fullscreen)').matches || navigator.standalone === true

// A phone held upright shows the game turned a quarter, so it plays sideways like an installed
// app on Android. Touches then arrive in screen axes and are turned back into the game's.
const upright = matchMedia('(orientation: portrait)')
let sideways = false
function fitOrientation() {
  sideways = handheld && upright.matches
  document.documentElement.classList.toggle('sideways', sideways)
}
fitOrientation()
upright.addEventListener('change', fitOrientation)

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

// Each run gets its own seed, which decides every level below the first.
const newRun = () => wasm.sg_open(crypto.getRandomValues(new BigUint64Array(1))[0])

let game = newRun()
let image = null
let keys = 0
let turn = 0
let playing = false
let last = 0

// Sound. The files start downloading at once; they are decoded once the first dive makes an
// audio context, which browsers only allow after a tap or click.
const fetched = new Map([...SOUNDS.map(([, name]) => name), 'music'].map((name) => [
  name,
  fetch(`sound/${name}.mp3`).then((r) => (r.ok ? r.arrayBuffer() : null)).catch(() => null),
]))
const decoded = new Map()
let audio = null
let effects = null
let score = null
let music = null
let musicOn = localStorage.getItem('saltgrave-music') !== 'off'

function openAudio() {
  if (audio) return audio.resume()
  audio = new AudioContext()
  effects = audio.createGain()
  effects.connect(audio.destination)
  score = audio.createGain()
  score.gain.value = musicOn ? MUSIC_VOLUME : 0
  score.connect(audio.destination)
  for (const [name, bytes] of fetched) {
    decoded.set(name, bytes.then((b) => (b ? audio.decodeAudioData(b) : null)).catch(() => null))
  }
}

async function play(name, volume) {
  const buffer = await decoded.get(name)
  if (!buffer) return
  const source = audio.createBufferSource()
  const gain = audio.createGain()
  source.buffer = buffer
  gain.gain.value = volume
  source.connect(gain).connect(effects)
  source.start()
}

function musicLevel(level, seconds = 0.4) {
  if (!score) return
  const now = audio.currentTime
  score.gain.cancelScheduledValues(now)
  score.gain.setValueAtTime(score.gain.value, now)
  score.gain.linearRampToValueAtTime(musicOn ? level * MUSIC_VOLUME : 0, now + seconds)
}

async function startMusic() {
  const buffer = await decoded.get('music')
  if (!buffer || music) return
  music = audio.createBufferSource()
  music.buffer = buffer
  music.loop = true
  music.loopStart = MUSIC_PAD
  music.loopEnd = MUSIC_PAD + MUSIC_LOOP
  music.connect(score)
  music.start(0, MUSIC_PAD)
}

function stopMusic(seconds) {
  if (!music) return
  musicLevel(0, seconds)
  music.stop(audio.currentTime + seconds)
  music = null
}

function showMusicSetting() {
  $('music').textContent = `Music: ${musicOn ? 'on' : 'off'}`
}
showMusicSetting()
$('music').addEventListener('click', () => {
  musicOn = !musicOn
  localStorage.setItem('saltgrave-music', musicOn ? 'on' : 'off')
  showMusicSetting()
  musicLevel(playing ? 1 : 0.35, 0.2)
})

function show() {
  wasm.sg_frame(game, fb, W * H)
  // Growing the wasm memory replaces its buffer, so the view over it is rebuilt when stale.
  if (!image || image.data.buffer !== wasm.memory.buffer) {
    image = new ImageData(new Uint8ClampedArray(wasm.memory.buffer, fb, W * H * 4), W, H)
  }
  ctx.putImageData(image, 0, 0)
}

function pause(title, button, ended = false) {
  playing = false
  keys = 0
  fingers.clear()
  blurb.textContent = title
  go.textContent = button
  $('stop').hidden = true
  card.hidden = false
  if (ended) stopMusic(2.5)
  else musicLevel(0.35)
  if (document.pointerLockElement) document.exitPointerLock()
  checkForUpdate()
}

function frame(now) {
  if (!playing) return
  const dt = Math.min(0.05, (now - last) / 1000)
  last = now
  const events = wasm.sg_tick(game, dt, keys, turn) >>> 0
  turn = 0
  if (audio) for (const [flag, name, volume] of SOUNDS) if (events & flag) play(name, volume)
  show()
  const phase = wasm.sg_stat(game, 0)
  if (phase === 1) return pause('The mine keeps you. The husks close in and the water goes dark.', 'Dive again', true)
  if (phase === 2) {
    const depth = wasm.sg_stat(game, 6)
    pause(`Level ${depth} is behind you. Ride the lift up into daylight, or send it further down?`, `Go down to level ${depth + 1}`)
    $('stop').hidden = false
    return
  }
  requestAnimationFrame(frame)
}

function start() {
  const phase = wasm.sg_stat(game, 0)
  if (phase === 2) wasm.sg_descend(game)
  if (phase === 1) {
    wasm.sg_close(game)
    game = newRun()
  }
  openAudio()
  startMusic()
  musicLevel(1)
  card.hidden = true
  help.hidden = true
  playing = true
  last = performance.now()
  if (!handheld) canvas.requestPointerLock?.()
  // An installed Android app already opens sideways; this also holds a full-screen tab there.
  screen.orientation?.lock?.('landscape').catch(() => {})
  requestAnimationFrame(frame)
}

go.addEventListener('click', start)
$('stop').addEventListener('click', () => {
  const depth = wasm.sg_stat(game, 6)
  wasm.sg_close(game)
  game = newRun()
  show()
  pause(`The lift carries you up into daylight. You cleared ${depth} ${depth === 1 ? 'level' : 'levels'}.`, 'Dive again', true)
})

canvas.addEventListener('mousedown', () => {
  if (!playing || handheld) return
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
// Leaving the app on a phone pauses the dive and quiets the music.
document.addEventListener('visibilitychange', () => {
  if (document.hidden && playing) pause('Paused.', 'Resume')
  if (document.hidden) audio?.suspend()
  else if (audio && !card.hidden) audio.resume()
  if (!document.hidden) checkForUpdate()
})

// Touch: a finger that lands on the game's left half steers the diver like a thumbstick, and
// one on the right half turns the view as it drags or fires a flare if it lifts without
// dragging. When the game is shown sideways, the game's x axis runs down the screen.
const STICK_DEADZONE = 14
const TOUCH_TURN = 0.008
const MOVE_KEYS = 1 | 2 | 4 | 8
const fingers = new Map()
const along = (e) => (sideways ? { x: e.clientY, y: -e.clientX } : { x: e.clientX, y: e.clientY })

canvas.addEventListener('pointerdown', (e) => {
  if (e.pointerType !== 'touch' || !playing) return
  const box = canvas.getBoundingClientRect()
  const stick = sideways ? e.clientY - box.top < box.height / 2 : e.clientX - box.left < box.width / 2
  fingers.set(e.pointerId, { stick, ...along(e), dragged: false })
  canvas.setPointerCapture?.(e.pointerId)
  e.preventDefault()
})
canvas.addEventListener('pointermove', (e) => {
  const finger = fingers.get(e.pointerId)
  if (!finger) return
  const at = along(e)
  const dx = at.x - finger.x
  const dy = at.y - finger.y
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
  finger.x = at.x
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

// How to play and how to install, for this device. It opens by itself on the first visit.
let installPrompt = null
function installAdvice() {
  if (installed) return 'Saltgrave is installed. It plays offline and opens straight into the game.'
  // iPhones and iPads only install from the Share sheet; no browser there offers a button.
  if (ios) {
    if (/CriOS|FxiOS|EdgiOS/.test(ua)) return 'Tap Share, then Add to Home Screen. Saltgrave then opens full screen, sideways and offline from its icon.'
    return 'In Safari, tap Share (the square with an arrow), then Add to Home Screen. Saltgrave then opens full screen, sideways and offline from its icon.'
  }
  if (installPrompt) return 'Install Saltgrave to play it full screen and offline, like any other app.'
  const chromeLike = /Chrome|Chromium|Edg\//.test(ua) && !/OPR\//.test(ua)
  if (android) return 'Open the browser menu (⋮) and choose Install app or Add to Home screen. Saltgrave then opens full screen, sideways and offline from its icon.'
  if (/Firefox/.test(ua)) return 'Firefox cannot install web apps on a computer. Saltgrave plays fully in this tab, and Chrome, Edge or Safari can install it.'
  if (/Safari/.test(ua) && !chromeLike) return 'In Safari, choose File, then Add to Dock. Saltgrave then opens in its own window and plays offline.'
  if (chromeLike) return 'Click the install icon at the right of the address bar, or open the browser menu and choose Install Saltgrave.'
  return 'Use your browser\'s menu to install Saltgrave or add it to your home screen.'
}
function showInstall() {
  $('install-text').textContent = installAdvice()
  $('install').hidden = !installPrompt || ios
}
addEventListener('beforeinstallprompt', (e) => {
  e.preventDefault()
  installPrompt = e
  showInstall()
})
addEventListener('appinstalled', () => {
  installPrompt = null
  $('install-text').textContent = 'Saltgrave is installed. Open it from its icon to play full screen and offline.'
  $('install').hidden = true
})
$('install').addEventListener('click', async () => {
  if (!installPrompt) return
  const prompt = installPrompt
  installPrompt = null
  await prompt.prompt()
  showInstall()
})
function openHelp() {
  showInstall()
  help.hidden = false
  $('help-close').focus()
}
$('help-open').addEventListener('click', openHelp)
$('help-close').addEventListener('click', () => {
  help.hidden = true
  localStorage.setItem('saltgrave-help', 'seen')
  go.focus()
})
if (localStorage.getItem('saltgrave-help') !== 'seen') openHelp()

// Updates. The service worker keeps a copy of the game so an installed Saltgrave opens
// offline. When a newer build is published, its new worker waits, and the menu offers to
// reload into it.
let registration = null
let reloading = false
function offerUpdate(worker) {
  $('update').hidden = false
  $('reload').onclick = () => {
    reloading = true
    worker.postMessage('activate')
  }
}
function watch(worker) {
  worker.addEventListener('statechange', () => {
    if (worker.state === 'installed' && navigator.serviceWorker.controller) offerUpdate(worker)
  })
}
async function checkForUpdate(byHand = false) {
  if (!registration) return
  try {
    await registration.update()
  } catch {
    if (byHand) $('check').textContent = 'Offline, try again later'
    return
  }
  if (registration.waiting && navigator.serviceWorker.controller) return offerUpdate(registration.waiting)
  if (byHand && !registration.installing) $('check').textContent = 'Up to date'
}
if ('serviceWorker' in navigator) {
  navigator.serviceWorker.register('sw.js').then((reg) => {
    registration = reg
    $('build').textContent = VERSION
    $('version').hidden = false
    if (reg.waiting && navigator.serviceWorker.controller) offerUpdate(reg.waiting)
    if (reg.installing) watch(reg.installing)
    reg.addEventListener('updatefound', () => watch(reg.installing))
  }).catch(() => {})
  navigator.serviceWorker.addEventListener('controllerchange', () => {
    if (reloading) location.reload()
  })
}
$('check').addEventListener('click', async () => {
  $('check').textContent = 'Checking…'
  await checkForUpdate(true)
  setTimeout(() => { $('check').textContent = 'Check for updates' }, 4000)
})

show()

// Lets automated checks drive the game without a keyboard.
window.saltgrave = { wasm, game: () => game, show }
