#!/usr/bin/env bash

set -euo pipefail

app_path=$1
identity=$2
entitlements=$3

sign_args=(--force --options runtime --sign "$identity")
if [[ "$identity" != "-" ]]; then
  sign_args+=(--timestamp)
fi

# An ad-hoc signature carries no Team ID, so dyld's library validation rejects
# every bundled framework once the main executable runs with the hardened
# runtime, no matter how consistently the bundle was re-signed:
#   Library not loaded: @rpath/FlutterMacOS.framework/Versions/A/FlutterMacOS
#   mapping process and mapped file (non-platform) have different Team IDs
# Ad-hoc builds therefore have to opt out of library validation explicitly.
# Signed builds (real identity) keep the strict default.
app_entitlements="$entitlements"
if [[ "$identity" == "-" ]]; then
  app_entitlements="$(mktemp "${TMPDIR:-/tmp}/rustdesk-adhoc-entitlements.XXXXXX")"
  trap 'rm -f "$app_entitlements"' EXIT
  cp "$entitlements" "$app_entitlements"
  /usr/libexec/PlistBuddy -c 'Delete :com.apple.security.cs.disable-library-validation' \
    "$app_entitlements" >/dev/null 2>&1 || true
  /usr/libexec/PlistBuddy -c 'Add :com.apple.security.cs.disable-library-validation bool true' \
    "$app_entitlements"
fi

frameworks_path="$app_path/Contents/Frameworks"
if [[ -d "$frameworks_path" ]]; then
  while IFS= read -r -d '' code; do
    if file -b "$code" | grep -q 'Mach-O'; then
      codesign "${sign_args[@]}" "$code"
    fi
  done < <(find "$frameworks_path" -type f -print0)

  while IFS= read -r -d '' framework; do
    codesign "${sign_args[@]}" "$framework"
  done < <(find "$frameworks_path" -depth -type d -name '*.framework' -print0)
fi

service_path="$app_path/Contents/MacOS/service"
if [[ -f "$service_path" ]]; then
  codesign "${sign_args[@]}" "$service_path"
fi

codesign "${sign_args[@]}" --generate-entitlement-der \
  --entitlements "$app_entitlements" "$app_path"
codesign --verify --deep --strict --verbose=2 "$app_path"

actual_entitlements=$(codesign -d --entitlements :- "$app_path" 2>/dev/null)
audio_input=$(plutil -extract 'com\.apple\.security\.device\.audio-input' raw - \
  <<<"$actual_entitlements")
if [[ "$audio_input" != "true" ]]; then
  echo "Missing com.apple.security.device.audio-input entitlement" >&2
  exit 1
fi
