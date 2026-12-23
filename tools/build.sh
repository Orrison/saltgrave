#!/usr/bin/env bash
# Compiles the game to web/saltgrave.wasm, the one file the page needs that is not in Git.
set -euo pipefail
cd "$(dirname "$0")/.."
blood build saltgrave --target wasm32-unknown-unknown --emit cdylib -o web/saltgrave.wasm
