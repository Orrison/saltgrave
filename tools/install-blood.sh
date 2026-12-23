#!/usr/bin/env bash
# Installs the Blood compiler version Saltgrave is built with into ~/.blood, unless it is
# already there. Blood also needs Clang 19 or newer and wasm-ld on PATH; BLOOD_CC and
# BLOOD_WASM_LD name them when they are not called clang and wasm-ld.
set -euo pipefail

BLOOD_VERSION=0.0.19

if [ -x "$HOME/.blood/toolchains/v$BLOOD_VERSION/blood" ]; then
  echo "Blood $BLOOD_VERSION is already installed"
  exit 0
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
curl -fsSL --compressed -o "$tmp/install.sh" \
  "https://raw.githubusercontent.com/anomalyco/blood/v$BLOOD_VERSION/tools/install/install.sh"
sh "$tmp/install.sh" --version "$BLOOD_VERSION"
