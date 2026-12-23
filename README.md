# Saltgrave

An original first-person shooter written in [Blood](https://github.com/anomalyco/blood) and
compiled to WebAssembly. You are a salvage diver in a drowned salt mine: find the three lamp
cores, wake the lift, and get out past the salt husks and brine wisps.

**Play it at https://orrison.github.io/saltgrave/**

The engine is a grid raycaster that draws into a 320 by 200 pixel buffer. All art is generated
by arithmetic when a game opens, so there are no image files.

## Layout

| File | What it holds |
| --- | --- |
| `world.blood` | The level map and the rules: movement, the flare caster, creatures, pickups |
| `render.blood` | The view: floor, walls, sprites, the caster and the gauges |
| `art.blood` | The wall textures and sprites |
| `main.blood` | The functions the web page calls (`sg_open`, `sg_tick`, `sg_frame`, `sg_stat`, `sg_close`) |
| `game_tests.blood` | Tests of the rules |
| `web/` | The page: `index.html`, `game.js` (canvas, input, sound), the built `saltgrave.wasm`, and the app manifest, icons and service worker that make it installable |
| `tools/` | `install-blood.sh` installs the compiler, `build.sh` compiles the game, and `make-icons.mjs` redraws the app icons (needs Node and ImageMagick) |

## Build and run

Needs Clang 19 or newer and `wasm-ld`. `tools/install-blood.sh` installs the Blood version the
game is built with.

```sh
tools/install-blood.sh
export PATH="$HOME/.blood/bin:$PATH"
blood test
tools/build.sh
python3 -m http.server 8000 --directory web
```

Then open http://localhost:8000.

## Controls

W A S D to move, mouse or arrow keys to turn, click or space to fire a flare, Esc to pause.
On a touch screen, drag the left half to move, drag the right half to turn, and tap the right
half to fire.

## Hosting and installing

Every push to `main` is tested, built and published to GitHub Pages by
`.github/workflows/pages.yml`.

Everything in `web/` is a static file and the game runs entirely in the browser, so any other
static host works too: build the game, then upload the folder as it is. All paths are relative, so it also works from a
subfolder such as `https://name.github.io/saltgrave/`.

Saltgrave is a progressive web app. Served over HTTPS, a browser offers to install it, and
once it has been opened it plays with no connection. The service worker asks the network
first and falls back to its saved copy, so players who are online always get the newest build.

## License

[MIT](LICENSE)
