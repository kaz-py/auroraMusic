#!/usr/bin/env bash
# Prepares the pinned Android yt-dlp zipimport executable for packaging.
# Mirrors scripts/setup_android_ytdlp.ps1 for Linux and macOS.
# Usage: setup_android_ytdlp.sh [output_directory]
set -euo pipefail

script_directory="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
lock_file="$script_directory/android_ytdlp.lock.json"
output_directory="${1-}"
if [ -z "$output_directory" ]; then
    output_directory="$script_directory/../tools/android/yt-dlp-res"
fi
mkdir -p "$output_directory"
output_directory="$(cd "$output_directory" && pwd -P)"

raw_directory="$output_directory/raw"
resource="$raw_directory/ytdlp"
license_directory="$output_directory/../licenses"

read_lock_field() {
    python3 -I - "$lock_file" "$1" <<'PY'
import json
import re
import sys

lock_path, field = sys.argv[1], sys.argv[2]
with open(lock_path, encoding="utf-8") as handle:
    lock = json.load(handle)
if not isinstance(lock, dict):
    sys.exit("Invalid Android yt-dlp provenance lock.")
expected = {
    "repository": "yt-dlp/yt-dlp-nightly-builds",
    "asset": "yt-dlp",
}
if any(lock.get(key) != value for key, value in expected.items()):
    sys.exit("Invalid Android yt-dlp provenance lock.")
version = lock.get("version")
if not isinstance(version, str) or not re.fullmatch(r"\d{4}\.\d{2}\.\d{2}\.\d{6}", version):
    sys.exit("Invalid Android yt-dlp provenance lock.")
commit = lock.get("sourceCommit")
if not isinstance(commit, str) or not re.fullmatch(r"[0-9a-f]{40}", commit):
    sys.exit("Invalid Android yt-dlp provenance lock.")
sha256 = lock.get("sha256")
if not isinstance(sha256, str) or not re.fullmatch(r"[0-9a-f]{64}", sha256):
    sys.exit("Invalid Android yt-dlp provenance lock.")
expected_url = (
    "https://github.com/yt-dlp/yt-dlp-nightly-builds/releases/download/"
    f"{version}/yt-dlp"
)
if lock.get("url") != expected_url:
    sys.exit("Invalid Android yt-dlp provenance lock.")
values = {
    "version": version,
    "source_commit": commit,
    "sha256": sha256,
    "url": expected_url,
}
print(values[field])
PY
}

version="$(read_lock_field version)"
source_commit="$(read_lock_field source_commit)"
expected_sha256="$(read_lock_field sha256)"
asset_url="$(read_lock_field url)"

sha256_of() {
    if command -v sha256sum >/dev/null 2>&1; then
        local digest
        read -r digest _ < <(sha256sum "$1")
        [ -n "$digest" ] || return 1
        printf '%s\n' "$digest"
    else
        python3 -I - "$1" <<'PY'
import hashlib
import sys

digest = hashlib.sha256()
with open(sys.argv[1], "rb") as handle:
    for chunk in iter(lambda: handle.read(1 << 20), b""):
        digest.update(chunk)
print(digest.hexdigest())
PY
    fi
}

licenses_present() {
    local notice
    for notice in LICENSE THIRD_PARTY_LICENSES.txt; do
        [ -s "$license_directory/yt-dlp-$notice" ] || return 1
    done
}

mkdir -p "$raw_directory"
if [ -f "$resource" ] && [ "$(sha256_of "$resource")" = "$expected_sha256" ] && licenses_present; then
    printf 'yt-dlp %s is already prepared for Android (SHA-256 verified).\n' "$version"
    exit 0
fi

temporary="$(mktemp "$output_directory/.yt-dlp-XXXXXXXX")"
license_temporary=""
cleanup() {
    rm -f "$temporary"
    if [ -n "$license_temporary" ]; then
        rm -f "$license_temporary"
    fi
}
trap cleanup EXIT

curl --fail --location --silent --show-error --retry 2 --retry-delay 2 \
    --connect-timeout 30 --max-time 600 --output "$temporary" "$asset_url"

actual_sha256="$(sha256_of "$temporary")"
if [ "$actual_sha256" != "$expected_sha256" ]; then
    printf 'yt-dlp SHA-256 mismatch: %s\n' "$actual_sha256" >&2
    exit 1
fi

python3 -I - "$temporary" <<'PY'
import io
import re
import sys
import zipfile

path = sys.argv[1]
with open(path, "rb") as handle:
    payload = handle.read()
if len(payload) < 4 or payload[:4] != b"#!/u":
    sys.exit("Downloaded yt-dlp is not the expected zipimport executable.")
# The library resource is the Python shebang followed by a ZIP archive.
zip_offset = -1
for index in range(4, min(len(payload) - 3, 256)):
    if payload[index:index + 4] == b"PK\x03\x04":
        zip_offset = index
        break
if zip_offset < 0:
    sys.exit("yt-dlp executable does not contain the expected zipimport payload.")
try:
    archive = zipfile.ZipFile(io.BytesIO(payload[zip_offset:]))
except zipfile.BadZipFile:
    sys.exit("yt-dlp executable does not contain the expected zipimport payload.")
with archive:
    names = set(archive.namelist())
    if "__main__.py" not in names:
        sys.exit("yt-dlp ZIP payload is missing __main__.py.")
    if "yt_dlp_ejs/_version.py" not in names:
        sys.exit("yt-dlp ZIP payload is missing the bundled EJS package.")
    module = archive.read("yt_dlp_ejs/_version.py").decode("utf-8", "replace")
if not re.search(r"__version__\s*=\s*version\s*=\s*'0\.8\.0'", module):
    sys.exit("yt-dlp ZIP payload does not contain the pinned EJS 0.8.0 bundle.")
PY

mkdir -p "$license_directory"
for notice in LICENSE THIRD_PARTY_LICENSES.txt; do
    license_temporary="$(mktemp "$output_directory/.yt-dlp-license-XXXXXXXX")"
    curl --fail --location --silent --show-error --retry 2 --retry-delay 2 \
        --connect-timeout 30 --max-time 60 --output "$license_temporary" \
        "https://raw.githubusercontent.com/yt-dlp/yt-dlp/$source_commit/$notice"
    mv -f "$license_temporary" "$license_directory/yt-dlp-$notice"
    license_temporary=""
done

mv -f "$temporary" "$resource"
printf 'Prepared yt-dlp %s for Android (SHA-256 verified).\n' "$version"
