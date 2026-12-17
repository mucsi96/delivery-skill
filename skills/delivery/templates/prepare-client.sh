#!/bin/bash
# Splits the tested client build into Blob assets and the index document, pointing
# the document's <script>/<link> URLs at the asset origin. Bundles are not changed
# and the document base stays `/`.
#
# Usage: prepare-client.sh <build> <output> <asset-base-url> <app-origin>

set -euo pipefail
shopt -s nocasematch
# Bash 5.2+ would otherwise treat `&` in a ${var/pattern/replacement} replacement as the match.
shopt -u patsub_replacement 2>/dev/null || true

if [ "$#" -ne 4 ]; then
  echo 'Usage: prepare-client.sh <build> <output> <asset-base-url> <app-origin>' >&2
  exit 1
fi

build=$1
destination=$2
asset_base_url="${3%/}/"
app_origin="${4%/}"

fail() {
  echo "$1" >&2
  exit 1
}

test -f "$build/index.html" || fail "Missing $build/index.html"
if [ -n "$(find "$build" -type l -print -quit)" ]; then
  fail "Unexpected symlink in $build"
fi

mkdir -p "$destination/assets" "$destination/documents"
cp -R "$build/." "$destination/assets/"
mv "$destination/assets/index.html" "$destination/documents/index.html"

# Rewrites one <script> or <link> tag; the result is left in $tag.
rewrite_tag() {
  local attribute=href
  [[ $tag =~ ^\<script ]] && attribute=src

  local url_pattern="[[:space:]]${attribute}=(\"([^\"]*)\"|'([^']*)')"
  [[ $tag =~ $url_pattern ]] || return 0
  local attribute_text=${BASH_REMATCH[0]}
  local path=${BASH_REMATCH[2]}${BASH_REMATCH[3]}

  if [[ $path =~ ^([a-z][a-z0-9+.-]*:|//) ]]; then
    fail "Build assets must be local: $path"
  fi
  while [[ $path == /* || $path == ./* ]]; do
    path=${path#/}
    path=${path#./}
  done
  if [[ /$path/ == */../* ]]; then
    fail "Build assets must stay inside the build: $path"
  fi
  tag=${tag/"$attribute_text"/ ${attribute}=\"${asset_base_url}${path}\"}

  local crossorigin_pattern="[[:space:]]+crossorigin(=(\"[^\"]*\"|'[^']*'|[^[:space:]>]+))?"
  while [[ $tag =~ $crossorigin_pattern ]]; do
    tag=${tag/"${BASH_REMATCH[0]}"/}
  done
  local end_pattern='[[:space:]]*/?>$'
  [[ $tag =~ $end_pattern ]]
  tag="${tag%"${BASH_REMATCH[0]}"} crossorigin=\"anonymous\">"
}

document="$destination/documents/index.html"
rest=$(<"$document")
html=''
tag_pattern='<(script|link)([[:space:]][^>]*)?>'
while [[ $rest =~ $tag_pattern ]]; do
  tag=${BASH_REMATCH[0]}
  html+=${rest%%"$tag"*}
  rest=${rest#*"$tag"}
  rewrite_tag
  html+=$tag
done
printf '%s\n' "$html$rest" > "$document"

# Navigation fields stay on the app origin, not the asset origin.
manifest="$destination/assets/manifest.webmanifest"
if [ -f "$manifest" ]; then
  jq -c --arg origin "$app_origin" '
    def on_app_origin:
      if test("^[a-zA-Z][a-zA-Z0-9+.-]*:") then .
      elif startswith("//") then "https:" + .
      else $origin + "/" + sub("^(\\./|/)+"; "")
      end;
    reduce ("id", "start_url", "scope") as $key (.; .[$key] = ((.[$key] // "/") | on_app_origin))
  ' "$manifest" > "$manifest.tmp"
  mv "$manifest.tmp" "$manifest"
fi
