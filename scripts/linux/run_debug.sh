#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."

# Never source .env or pass unrelated credentials to the Flutter build.
config="$(mktemp --suffix=.env)"
trap 'rm -f "$config"' EXIT
awk '
  /^[[:space:]]*AURORA_(CLOUD_URL|DISCORD_CLIENT_ID)[[:space:]]*=/ {
    key = value = $0
    sub(/[[:space:]]*=.*/, "", key)
    sub(/^[[:space:]]*/, "", key)
    sub(/^[^=]*=[[:space:]]*/, "", value)
    sub(/[[:space:]]*$/, "", value)
    if (value ~ /^".*"$/ || value ~ /^\047.*\047$/) value = substr(value, 2, length(value) - 2)
    values[key] = value
  }
  END {
    if (!values["AURORA_CLOUD_URL"] || !values["AURORA_DISCORD_CLIENT_ID"]) {
      print "Missing AURORA_CLOUD_URL or AURORA_DISCORD_CLIENT_ID in .env" > "/dev/stderr"
      exit 1
    }
    for (key in values) print key "=" values[key]
  }
' .env > "$config"
flutter run -d linux --dart-define-from-file="$config" "$@"
