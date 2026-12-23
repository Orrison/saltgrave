#!/usr/bin/env bash
# Checks the Lean proofs, then runs the game's level checker and the Lean one on the same levels
# and compares them. The argument is how many rounds of 14 levels to try (default 500).
# Needs the Blood compiler, Clang and elan (https://github.com/leanprover/elan).
set -euo pipefail
cd "$(dirname "$0")"
rounds=${1:-500}
lake build
lake env lean Axioms.lean
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# The dump calls the game's own functions, so it is compiled with the game's files.
for f in ../*.blood; do
  case $f in
    *_tests.blood | ../main.blood | ../package.blood) ;;
    *) cp "$f" "$work/" ;;
  esac
done
cp dump/*.blood "$work/"
(cd "$work" && blood build saltgrave.main -o dump)
"$work/dump" "$rounds" | .lake/build/bin/crosscheck
