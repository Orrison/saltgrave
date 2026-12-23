// The browser half of Saltgrave. The game is saltgrave.wasm, compiled from Blood, and it decides
// everything it can: what input does, when to pause, what the menu says, which sounds to play
// and how loud the music is. This file only does what needs a browser: it shows frames on a
// canvas, passes events in, puts the game's words on the page, plays the sounds it asks for,
// and handles installing and reloading into a newer build.

const W = 320
const H = 200
// CI replaces this with the commit it builds.
const VERSION = 'dev'

const $ = (id) => document.getElementById(id)
const canvas = $('view')
const card = $('card')
const help = $('help')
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

// Memory shared with the game: one frame of pixels, and room for text going either way.
// Growing the wasm memory replaces its buffer, so views over it are made afresh when used.
const TEXT = 4096
const fb = wasm.blood_alloc(W * H * 4, 16) >>> 0
const text = wasm.blood_alloc(TEXT, 16) >>> 0
if (fb === 0 || text === 0) throw new Error('Saltgrave could not allocate its buffers')
const give = (string) => new TextEncoder().encodeInto(string, new Uint8Array(wasm.memory.buffer, text, TEXT)).written
const words = (which) => {
  const length = wasm.sg_words(game, which, text, TEXT)
  return new TextDecoder().decode(new Uint8Array(wasm.memory.buffer, text, length))
}

// Must match the CLUE_* constants in app.blood.
const coarse = matchMedia('(pointer: coarse)').matches && !matchMedia('(any-pointer: fine)').matches
const installed = matchMedia('(display-mode: standalone), (display-mode: fullscreen)').matches || navigator.standalone === true
const clues = (coarse ? 1 : 0) | (navigator.maxTouchPoints > 1 ? 2 : 0) | (installed ? 4 : 0)

// Each run gets its own seed, which decides every level below the first.
const seed = () => crypto.getRandomValues(new BigUint64Array(1))[0]
const game = wasm.sg_open(seed(), text, give(navigator.userAgent), clues)
const stat = (which) => wasm.sg_stat(game, which)
const handheld = stat(8) === 1
const ios = stat(9) === 1
document.documentElement.dataset.device = handheld ? 'mobile' : 'computer'

// A phone held upright shows the game turned a quarter, so it plays sideways like an installed
// app on Android. The game turns touches back into its own axes.
const upright = matchMedia('(orientation: portrait)')
let sideways = false
function fitOrientation() {
  sideways = handheld && upright.matches
  document.documentElement.classList.toggle('sideways', sideways)
}
fitOrientation()
upright.addEventListener('change', fitOrientation)

// Sound. The files start downloading at once; they are decoded once the first dive makes an
// audio context, which browsers only allow after a tap or click.
const sounds = words(5).split(' ')
const fetched = new Map([...sounds, 'music'].map((name) => [
  name,
  fetch(`sound/${name}.mp3`).then((r) => (r.ok ? r.arrayBuffer() : null)).catch(() => null),
]))
const decoded = new Map()
let audio = null
let score = null
let music = null
wasm.sg_set_music(game, localStorage.getItem('saltgrave-music') !== 'off')

function openAudio() {
  if (audio) return audio.resume()
  audio = new AudioContext()
  score = audio.createGain()
  score.gain.value = 0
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
  source.connect(gain).connect(audio.destination)
  source.start()
}

function playSounds() {
  for (let i = wasm.sg_sound(game); i >= 0; i = wasm.sg_sound(game)) {
    if (audio) play(sounds[i], wasm.sg_volume(i))
  }
}

// Brings the music to where the game wants it.
async function syncMusic() {
  if (!audio) return
  const wanted = wasm.sg_score(game, 0) > 0
  const seconds = wasm.sg_score(game, 2)
  const now = audio.currentTime
  score.gain.cancelScheduledValues(now)
  score.gain.setValueAtTime(score.gain.value, now)
  score.gain.linearRampToValueAtTime(wasm.sg_score(game, 1), now + seconds)
  if (!wanted && music) {
    music.stop(now + seconds)
    music = null
  }
  const buffer = wanted && !music ? await decoded.get('music') : null
  if (!buffer || music || wasm.sg_score(game, 0) === 0) return
  music = audio.createBufferSource()
  music.buffer = buffer
  music.loop = true
  music.loopStart = wasm.sg_score(game, 3)
  music.loopEnd = wasm.sg_score(game, 4)
  music.connect(score)
  music.start(0, music.loopStart)
}

function show() {
  wasm.sg_frame(game, fb, W * H)
  ctx.putImageData(new ImageData(new Uint8ClampedArray(wasm.memory.buffer, fb, W * H * 4), W, H), 0, 0)
}

// Puts the page in step with the game after anything that may have changed the menu.
let diving = false
function sync() {
  const was = diving
  diving = stat(7) === 1
  card.hidden = diving
  $('blurb').textContent = words(0)
  $('go').textContent = words(1)
  $('stop').textContent = words(2)
  $('stop').hidden = words(2) === ''
  $('music').textContent = words(3)
  syncMusic()
  if (diving && !was) requestAnimationFrame(frame)
  if (was && !diving) {
    if (document.pointerLockElement) document.exitPointerLock()
    checkForUpdate()
  }
}

function frame(now) {
  if (!diving) return
  const on = wasm.sg_run(game, now)
  playSounds()
  show()
  if (on) requestAnimationFrame(frame)
  else sync()
}

function dive() {
  openAudio()
  help.hidden = true
  wasm.sg_press(game, 0, performance.now(), seed())
  if (!handheld) canvas.requestPointerLock?.()
  // An installed Android app already opens sideways; this also holds a full-screen tab there.
  screen.orientation?.lock?.('landscape').catch(() => {})
  sync()
}
$('go').addEventListener('click', dive)

// Admin tools, shown once the game accepts the code.
$('code-open').addEventListener('click', () => {
  $('code').hidden = !$('code').hidden
  if (!$('code').hidden) $('code-text').focus()
})
$('code').addEventListener('submit', (e) => {
  e.preventDefault()
  const right = wasm.sg_unlock(game, text, give($('code-text').value)) !== 0
  $('code-text').value = ''
  $('code-text').placeholder = right ? '' : 'Wrong code'
  if (!right) return
  $('code').hidden = true
  $('code-link').hidden = true
  $('admin').hidden = false
  $('level').focus()
})
$('admin').addEventListener('submit', (e) => {
  e.preventDefault()
  if (wasm.sg_jump(game, $('level').valueAsNumber, seed())) dive()
})
$('stop').addEventListener('click', () => {
  wasm.sg_press(game, 1, performance.now(), seed())
  show()
  sync()
})
$('music').addEventListener('click', () => {
  wasm.sg_set_music(game, stat(10) === 0)
  localStorage.setItem('saltgrave-music', stat(10) === 1 ? 'on' : 'off')
  sync()
})

canvas.addEventListener('mousedown', () => {
  if (diving && !handheld && document.pointerLockElement !== canvas) canvas.requestPointerLock?.()
  wasm.sg_trigger(game, 1)
})
addEventListener('mouseup', () => wasm.sg_trigger(game, 0))
// Browsers use Escape to let the mouse go without telling the page, so losing it pauses.
document.addEventListener('pointerlockchange', () => {
  if (document.pointerLockElement || !diving) return
  wasm.sg_pause(game)
  sync()
})
addEventListener('mousemove', (e) => {
  if (document.pointerLockElement === canvas) wasm.sg_look(game, e.movementX)
})
addEventListener('keydown', (e) => {
  if (wasm.sg_key(game, text, give(e.code), 1)) e.preventDefault()
  if (diving !== (stat(7) === 1)) sync()
})
addEventListener('keyup', (e) => { wasm.sg_key(game, text, give(e.code), 0) })
addEventListener('blur', () => wasm.sg_release(game))
// Leaving the app on a phone pauses the dive and quiets the music.
document.addEventListener('visibilitychange', () => {
  if (document.hidden) {
    wasm.sg_pause(game)
    sync()
    audio?.suspend()
    return
  }
  audio?.resume()
  checkForUpdate()
})

const TOUCHES = { pointerdown: 0, pointermove: 1, pointerup: 2, pointercancel: 3 }
for (const [type, what] of Object.entries(TOUCHES)) {
  canvas.addEventListener(type, (e) => {
    if (e.pointerType !== 'touch') return
    const box = canvas.getBoundingClientRect()
    wasm.sg_touch(game, what, e.pointerId, e.clientX - box.left, e.clientY - box.top, box.width, box.height, sideways)
    if (diving !== (stat(7) === 1)) sync()
    if (what !== 0 || !diving) return
    canvas.setPointerCapture?.(e.pointerId)
    e.preventDefault()
  })
}

// How to play and how to install, for this device. It opens by itself on the first visit.
let installPrompt = null
function offerInstall(prompt) {
  installPrompt = prompt
  wasm.sg_set_prompt(game, prompt !== null)
  $('install-text').textContent = words(4)
  $('install').hidden = !prompt || ios
}
addEventListener('beforeinstallprompt', (e) => {
  e.preventDefault()
  offerInstall(e)
})
addEventListener('appinstalled', () => {
  offerInstall(null)
  $('install-text').textContent = 'Saltgrave is installed. Open it from its icon to play full screen and offline.'
})
$('install').addEventListener('click', async () => {
  const prompt = installPrompt
  if (!prompt) return
  await prompt.prompt()
  offerInstall(null)
})
function openHelp() {
  offerInstall(installPrompt)
  help.hidden = false
  $('help-close').focus()
}
$('help-open').addEventListener('click', openHelp)
$('help-close').addEventListener('click', () => {
  help.hidden = true
  localStorage.setItem('saltgrave-help', 'seen')
  $('go').focus()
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

sync()
show()

// Lets automated checks drive the game without a keyboard.
window.saltgrave = { wasm, game: () => game, show }
