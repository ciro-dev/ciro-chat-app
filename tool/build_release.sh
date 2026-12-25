#!/usr/bin/env bash
# Builds the app for the stores.
#
#   tool/build_release.sh android          the App Bundle for Google Play
#   tool/build_release.sh ios              the archive for App Store Connect
#   tool/build_release.sh android --check  only the checks, no build
#
# Checks first what must never reach a store: a test server, and a secret in
# `.env` (that file is packed inside the app, where anyone can read it). It
# passes no --dart-define, so ENABLE_DEV_TOOLS and DEV_ADMIN_API_KEY stay off.
#
# Keep the folder build/symbols of every published version: without it nobody
# can read a crash report of that version.
set -euo pipefail
cd "$(dirname "$0")/.."

platform="${1:-}"
case "$platform" in
  android | ios) ;;
  *) echo "Usage: tool/build_release.sh android|ios [--check]" >&2; exit 2 ;;
esac

problems=()
problem() { problems+=("$1"); }

# ── .env ─────────────────────────────────────────────────────────────────────
name='[A-Za-z_][A-Za-z0-9_]*'
assign="^[[:space:]]*(export[[:space:]]+)?"
setting() { sed -nE "s/$assign$1[[:space:]]*=//p" .env | head -1 | sed 's/#.*//' | tr -d "\"' \r"; }

if [[ ! -f .env ]]; then
  problem ".env is missing. Copy .env.example and fill it in."
else
  known=" API_URL LIVEKIT_WS_URL EDFAPAY_RETURN_URL_PREFIXES "
  # Settings behind a # count too: comments are packed with the file.
  while IFS= read -r found; do
    [[ "$known" == *" $found "* ]] ||
      problem ".env has the unknown setting $found. Everything in .env can be read by anyone who has the app. Remove it."
  done < <(sed -E 's/^[[:space:]]*#+//' .env | sed -nE "s/$assign($name)[[:space:]]*=.*/\\2/p" | sort -u)
  while IFS= read -r found; do
    problem ".env sets $found twice."
  done < <(sed -nE "s/$assign($name)[[:space:]]*=.*/\\2/p" .env | sort | uniq -d)

  api_host="$(setting API_URL | sed -nE 's#^https://([^/:?]+).*#\1#p' | tr '[:upper:]' '[:lower:]')"
  if [[ -z "$api_host" ]]; then
    problem "API_URL in .env must start with https://."
  elif [[ "$api_host" =~ ngrok|(^|[.-])(dev|test|staging|local|example)([.-]|$)|^[0-9.]+$ || "$api_host" != *.* ]]; then
    problem "API_URL in .env is a test address ($api_host). Use the production address."
  fi
  [[ "$(setting LIVEKIT_WS_URL)" == wss://* ]] ||
    problem "LIVEKIT_WS_URL in .env must start with wss://."
fi

if ((${#problems[@]})); then
  echo "Not ready for a store build:" >&2
  printf ' - %s\n' "${problems[@]}" >&2
  exit 1
fi
echo "Checks passed."
[[ "${2:-}" == "--check" ]] && exit 0

# ── Build ────────────────────────────────────────────────────────────────────
target=$([[ "$platform" == android ]] && echo appbundle || echo ipa)
flutter build "$target" --release --obfuscate --split-debug-info="build/symbols/$platform"
