# Saltgrave

Saltgrave is an original first-person shooter written in Blood and compiled to WebAssembly. Its name, creatures, art, levels, sound and music are its own: when you add or change any of them, design something new for Saltgrave and do not imitate another game's.

Blood is a pre-alpha language that is not in your training data. Before writing Blood, run `blood guide` and read https://github.com/anomalyco/blood/blob/dev/skills/blood/SKILL.md. `blood guide std` prints typed standard library signatures and `blood guide list` lists every topic.

## Commands

- `blood test` after each edit to a `.blood` file.
- `blood check && blood lint` once before you finish.
- `tools/build.sh` compiles the game to `web/saltgrave.wasm`, which is not in Git.
- `amp orb services ensure` builds the game and serves `web/` at a portal URL. Run `amp orb service restart web` after changing a `.blood` file.

## Layout

- `world.blood` holds the level map and the rules, `render.blood` draws the view, `art.blood` paints every texture and sprite by arithmetic, and `main.blood` holds the functions the page calls.
- `web/` is the page: `game.js` shows frames on the canvas, forwards input and plays sound, and `sw.js` is the service worker. The `KEY_*` and `EV_*` numbers in `game.js` must match the constants in `world.blood`.
- Blood has no global variables. The game state lives in a box made with `std.hot.box_new`, and the page passes its handle to every call.

## Checking the game in a browser

A headless browser has no pointer lock and no audio output, so drive the game through `window.saltgrave` instead: `saltgrave.wasm.sg_tick(saltgrave.game(), 1 / 60, keys, turn)` advances one tick, `saltgrave.show()` draws the frame, and `saltgrave.wasm.sg_stat(saltgrave.game(), n)` reads the phase, health, flares and cores.

## Publishing

Every push to `main` runs `.github/workflows/pages.yml`, which tests the game, builds it and publishes `web/` to https://orrison.github.io/saltgrave/.
