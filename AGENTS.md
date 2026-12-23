# Saltgrave

Saltgrave is an original first-person shooter written in Blood and compiled to WebAssembly. Its name, creatures, art, levels, sound and music are its own: when you add or change any of them, design something new for Saltgrave and do not imitate another game's.

Blood is a pre-alpha language that is not in your training data. Before writing Blood, run `blood guide` and read https://github.com/anomalyco/blood/blob/dev/skills/blood/SKILL.md. `blood guide std` prints typed standard library signatures and `blood guide list` lists every topic.

## Commands

- `blood test` after each edit to a `.blood` file.
- `blood check && blood lint` once before you finish.
- `tools/build.sh` compiles the game to `web/saltgrave.wasm`, which is not in Git.
- `node tools/import-art.mjs` after changing a picture in `art/` or the tool: it rewrites `art_data.blood`. Needs ImageMagick.
- `tools/make-sounds.sh` after changing `tools/sound/sound.blood`: it renders the music and effects with Blood's `audio` package and writes `web/sound/*.mp3`. Needs ffmpeg.
- `amp orb services ensure` builds the game and serves `web/` at a portal URL. Run `amp orb service restart web` after changing a `.blood` file.

## Layout

- `world.blood` holds the rules, `level.blood` the level type, level 1's map and the fairness checker `Level.faults`, `gen.blood` the generator for the levels below it, `depth.blood` which creatures live at each depth, how hard they are and the themes, and `app.blood` input, the menu, sounds and admin tools. `render.blood` draws the view, `art.blood` unpacks the painted pictures and paints the lift door and flying flares by arithmetic, and `main.blood` holds the functions the page calls.
- `art/` holds the source pictures of the flare caster, both creatures, the items, the exit rope, the gauges on the player's view (`gem`, `shell` and `gauge`, already at the size they are shown) and the wall, floor and shaft tiles. `tools/import-art.mjs` shrinks them to game size and packs them into `art_data.blood`, which is generated: do not edit it by hand. The items, rope, gauges and tiles come from `tools/art/`: `generate.py` draws them from the prompts in `assets.json` with Hugging Face image models into `raw/`, and `process.py` cuts them out or makes them tile into `art/`. Choose seeds with `generate.py <name> --try 1 2 3`, which writes drafts to the ignored `raw/try/`.
- `tools/sound/` is a separate Blood package, outside the game's, that composes the music and sound effects; `web/sound/` holds what it renders. Music and effects are original to Saltgrave.
- `Level.faults` and what it calls use whole numbers only, because the Lean proofs in `proofs/` mirror them: change them together, then run `proofs/check.sh` (needs elan). CI runs it too, and a failure stops the deploy.
- `web/` is the page: `game.js` is a thin host that only does what needs a browser API. Put decisions in `app.blood`. It shows frames, passes input in, shows the game's words, plays the sounds it asks for, and handles installing, updating and reloading; `sw.js` is the service worker. The clue numbers in `game.js` must match `CLUE_*` in `app.blood`, `SOUNDS` in `app.blood` is in the order of the `EV_*` bits, and the sound names there and in `sw.js` must match the files in `web/sound/`.
- CI replaces `const VERSION = 'dev'` in `sw.js` and `game.js` with the commit. A changed `sw.js` is how installed copies find a newer build, so keep that line exactly as it is.
- Blood has no global variables. The game state lives in a box made with `std.hot.box_new`, and the page passes its handle to every call.

## Checking the game in a browser

A headless browser has no pointer lock and no audio output, so drive the game through `window.saltgrave` instead. The How to play panel (`#help`) opens over the view on a first visit; hide it along with `#card` before taking screenshots. With a phone emulated upright, the page turns the whole game a quarter turn (the `sideways` class on `<html>`), so screenshots come out rotated. `saltgrave.wasm.sg_tick(saltgrave.game(), 1 / 60, keys, turn)` advances one tick, `saltgrave.show()` draws the frame, and `saltgrave.wasm.sg_stat(saltgrave.game(), n)` reads the phase, health, flares and cores. To see a deep level, enter the admin code (`ADMIN_CODE` in `app.blood`) under Code in the menu and jump to it.

## Publishing

Every push to `main` runs `.github/workflows/pages.yml`, which tests the game, runs `proofs/check.sh`, builds it and publishes `web/` to https://orrison.github.io/saltgrave/.
