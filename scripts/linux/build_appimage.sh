#!/usr/bin/env bash
# Usage: build_appimage.sh <packaged-linux-directory> <output.AppImage>
set -euo pipefail

bundle="$(realpath "${1:?Missing Linux package directory}")"
output="$(realpath -m "${2:?Missing AppImage output path}")"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
cd "$tmp"

curl --fail --silent --show-error --location --proto '=https' \
  --output appimagetool \
  https://github.com/AppImage/appimagetool/releases/download/1.9.1/appimagetool-x86_64.AppImage
printf '%s  %s\n' ed4ce84f0d9caff66f50bcca6ff6f35aae54ce8135408b3fa33abfc3cb384eb0 appimagetool | sha256sum --check --status
chmod +x appimagetool
./appimagetool --appimage-extract >/dev/null

# appimagetool otherwise downloads and embeds an unverified runtime.
curl --fail --silent --show-error --location --proto '=https' \
  --output runtime-x86_64 \
  https://github.com/AppImage/type2-runtime/releases/download/continuous/runtime-x86_64
printf '%s  %s\n' 617aa77314d57c8b8e4fae9c3f0b35af7b30d5529cb69e98f64f92510ed98a46 runtime-x86_64 | sha256sum --check --status

appdir="Aurora.AppDir"
mkdir -p "$appdir/usr/bin" "$(dirname "$output")"
cp -a "$bundle/aurora_music" "$bundle/data" "$bundle/lib" "$appdir/usr/bin/"
cp "$bundle/com.aurora.aurora_music.desktop" "$bundle/com.aurora.aurora_music.png" "$appdir/"
sed -i 's/^Exec=aurora-music /Exec=aurora_music /' "$appdir/com.aurora.aurora_music.desktop"
cat > "$appdir/AppRun" <<'APP_RUN'
#!/bin/sh
set -eu
appdir=${APPDIR:-$(dirname "$(readlink -f "$0")")}
exec "$appdir/usr/bin/aurora_music" "$@"
APP_RUN
chmod +x "$appdir/AppRun"
ARCH=x86_64 ./squashfs-root/AppRun --runtime-file runtime-x86_64 "$appdir" "$output"
