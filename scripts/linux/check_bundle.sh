#!/usr/bin/env bash
# Comprueba que el bundle de Aurora no tiene bibliotecas sin resolver.
# Uso: check_bundle.sh <bundle_dir> [--jammy]
set -euo pipefail

bundle="${1:?Uso: check_bundle.sh <bundle_dir>}"
if [[ ! -x "$bundle/aurora_music" ]]; then
  echo "$bundle/aurora_music no existe o no es ejecutable" >&2
  exit 1
fi
status=0

check_abi() {
  local file="$1" elf prefix ceiling required isa
  elf="$(LC_ALL=C readelf --wide --notes --version-info "$file")" || return 1
  isa="$(awk -F 'x86 ISA needed: ' 'NF > 1 {print $2}' <<<"$elf")"
  if grep -Eq '(^|[ ,])x86-64-v[234]([ ,]|$)' <<<"$isa"; then
    printf '%s → ISA superior a x86-64-baseline: %s\n' "$(basename "$file")" "$isa"
    status=1
  fi
  for ceiling in GLIBC_2.35 GLIBCXX_3.4.30; do
    prefix="${ceiling%_*}_"
    required="$(awk -v prefix="$prefix" '
      /^Version .* section/ { needs = /^Version needs section/ }
      needs && /Name:/ {
        for (i = 1; i < NF; i++)
          if ($i == "Name:" && $(i+1) ~ ("^" prefix "[0-9]")) print $(i+1)
      }
    ' <<<"$elf" | sort -V | tail -n 1)"
    if [[ -n "$required" && "$required" != "$ceiling" ]] &&
       [[ "$(printf '%s\n' "$ceiling" "$required" | sort -V | tail -n 1)" == "$required" ]]; then
      echo "$(basename "$file") → requiere $required; Ubuntu 22.04 ofrece $ceiling"
      status=1
    fi
  done
}

for file in "$bundle/aurora_music" "$bundle"/lib/*.so*; do
  [ -f "$file" ] || continue
  # libdartjni (paquete jni) pide libjvm.so, pero solo se abre en Android.
  [ "$(basename "$file")" != libdartjni.so ] || continue
  # Como en ejecución: las dependencias entre códecs se resuelven dentro del bundle.
  if ! dependencies="$(LD_LIBRARY_PATH="$bundle/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" \
      ldd "$file" 2>&1)"; then
    printf '%s → %s\n' "$(basename "$file")" "$dependencies"
    status=1
  fi
  while IFS= read -r missing; do
    echo "$(basename "$file") → falta $missing"
    status=1
  done < <(awk '$2 == "=>" && $3 == "not" && $4 == "found" {print $1}' <<<"$dependencies")
  if grep -q 'version .* not found' <<<"$dependencies"; then
    grep 'version .* not found' <<<"$dependencies"
    status=1
  fi
  if [[ "${2:-}" == --jammy ]]; then
    check_abi "$file" || status=1
  fi
done

# Flutter abre EGL y GLES al arrancar (dlopen), así que ldd no las ve.
cache="$({ command -v ldconfig >/dev/null && ldconfig -p || /sbin/ldconfig -p; } 2>/dev/null || true)"
for lib in libEGL.so.1 libGLESv2.so.2; do
  if ! grep -q "[[:space:]]$lib " <<<"$cache"; then
    echo "aurora_music → falta $lib"
    status=1
  fi
done

exit "$status"
