#!/bin/sh
# Vergleichsdaten neu erzeugen: e2e/parity.sh <ausgabe-ordner> [anzahl-spiele] [startwert]
set -e
cd "$(dirname "$0")/.."
mkdir -p "$1"
npx rolldown e2e/parity.ts --platform node --format esm --file dist-parity/parity.mjs >/dev/null
node dist-parity/parity.mjs "$@"
rm -rf dist-parity
