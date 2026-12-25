#!/usr/bin/env bash
# Builds the app for the stores.
#
#   tool/build_release.sh android          the App Bundle for Google Play
#   tool/build_release.sh ios              the archive for App Store Connect
#   tool/build_release.sh android --check  only the checks, no build
#
# Checks first what must never reach a store: a test server, a secret in `.env`
# (that file is packed inside the app, where anyone can read it), and an Android
# app signed with the debug key. How to make the key: docs/release.md. Also that
# the Firebase files belong to this app: without that no notification arrives.
# It passes no --dart-define, so ENABLE_DEV_TOOLS and DEV_ADMIN_API_KEY stay off.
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

# ── Android upload key ───────────────────────────────────────────────────────
if [[ "$platform" == android ]]; then
  key_setting() { sed -nE "s/^[[:space:]]*$1[[:space:]]*[=:][[:space:]]*//p" android/key.properties | tail -1 | tr -d '\r'; }
  if [[ ! -f android/key.properties ]]; then
    problem "android/key.properties is missing, so the app would be signed with the debug key. See docs/release.md."
  else
    for key in storeFile storePassword keyAlias keyPassword; do
      [[ -n "$(key_setting $key)" ]] || problem "android/key.properties has no $key."
    done
    store="$(key_setting storeFile)"
    [[ "$store" == /* ]] || store="android/$store"
    [[ -f "$store" ]] || problem "The key file named in android/key.properties does not exist."
  fi
fi

# ── Branch dev ───────────────────────────────────────────────────────────────
# There the money features are on by default (docs/release.md).
if grep -A3 "fromEnvironment($" lib/core/theme/app_constants.dart |
  grep -A1 "'MONEY_FEATURES'" | grep -q 'defaultValue: true'; then
  problem "The wallet, the allowance and Ciro Fuel are on (branch dev). Build the store app from another branch."
fi

# ── Name of the app and Firebase ──────────────────────────────────────────────
if [[ "$platform" == android ]]; then
  app_id="$(sed -nE 's/^[[:space:]]*applicationId[[:space:]]*=[[:space:]]*"([^"]+)".*/\1/p' android/app/build.gradle.kts)"
  firebase=android/app/google-services.json
  [[ "$app_id" != com.example.* ]] ||
    problem "applicationId is still $app_id. Google Play refuses com.example."
  grep -q "\"package_name\": \"$app_id\"" "$firebase" 2>/dev/null ||
    problem "$firebase is not for $app_id."
else
  app_id=com.cirochat.zooz.chinaparts
  firebase=ios/Runner/GoogleService-Info.plist
  grep -A1 '<key>BUNDLE_ID</key>' "$firebase" 2>/dev/null | grep -q "<string>$app_id</string>" ||
    problem "$firebase is not for $app_id."
  grep -q "iosBundleId: '$app_id'" lib/firebase_options.dart ||
    problem "lib/firebase_options.dart is not for $app_id. Run flutterfire configure."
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
