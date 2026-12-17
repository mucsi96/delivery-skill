#!/bin/bash
# Tests for prepare-client.sh. Run: scripts/prepare-client.test.sh

set -euo pipefail

script="$(cd "$(dirname "$0")" && pwd)/prepare-client.sh"
ASSETS='https://example.blob.core.windows.net/assets/'
APP='https://app.example.com'
failures=0

pass() { echo "ok - $1"; }
fail() { echo "not ok - $1: $2"; failures=$((failures + 1)); }

test_rewrites_document_links_and_keeps_bundles() {
  local name='points document asset links at Blob storage and keeps bundles unchanged'
  local dist out html
  dist=$(mktemp -d) out=$(mktemp -d)
  mkdir -p "$dist/assets"
  printf '%s' '<link rel="stylesheet" href="./assets/app.css"><script type="module" crossorigin src="./assets/app.js"></script>' > "$dist/index.html"
  printf '%s' 'import("./chunk.js")' > "$dist/assets/app.js"

  "$script" "$dist" "$out" "$ASSETS" "$APP"

  html=$(<"$out/documents/index.html")
  [[ $html == *'href="https://example.blob.core.windows.net/assets/assets/app.css" crossorigin="anonymous"'* ]] \
    || { fail "$name" "stylesheet not rewritten: $html"; return; }
  [[ $html == *'src="https://example.blob.core.windows.net/assets/assets/app.js" crossorigin="anonymous"'* ]] \
    || { fail "$name" "script not rewritten: $html"; return; }
  [ "$(<"$out/assets/assets/app.js")" = 'import("./chunk.js")' ] \
    || { fail "$name" 'bundle changed'; return; }
  [ ! -e "$out/assets/index.html" ] || { fail "$name" 'index.html left in assets'; return; }
  pass "$name"
}

test_keeps_manifest_navigation_on_app_origin() {
  local name='keeps manifest navigation on the app origin'
  local dist out
  dist=$(mktemp -d) out=$(mktemp -d)
  printf '%s' '<link rel="manifest" href="./manifest.webmanifest">' > "$dist/index.html"
  printf '%s' '{"name":"My App","start_url":"/"}' > "$dist/manifest.webmanifest"

  "$script" "$dist" "$out" "$ASSETS" "$APP"

  [ "$(jq -r '.start_url' "$out/assets/manifest.webmanifest")" = "$APP/" ] \
    || { fail "$name" 'start_url not on app origin'; return; }
  [ "$(jq -r '.scope' "$out/assets/manifest.webmanifest")" = "$APP/" ] \
    || { fail "$name" 'scope not on app origin'; return; }
  pass "$name"
}

test_rejects_assets_from_another_origin() {
  local name='rejects assets loaded from another origin'
  local dist out error
  dist=$(mktemp -d) out=$(mktemp -d)
  printf '%s' '<script src="https://cdn.example.com/x.js"></script>' > "$dist/index.html"

  if error=$("$script" "$dist" "$out" "$ASSETS" "$APP" 2>&1); then
    fail "$name" 'accepted a remote asset'
    return
  fi
  [[ $error == *'must be local'* ]] || { fail "$name" "unexpected error: $error"; return; }
  pass "$name"
}

test_rewrites_document_links_and_keeps_bundles
test_keeps_manifest_navigation_on_app_origin
test_rejects_assets_from_another_origin

[ "$failures" -eq 0 ]
