#!/usr/bin/env bash
# Installs Godot (and optionally its Android templates) on a CI runner, checking official SHA-512 sums.
set -euo pipefail
: "${GODOT:?}" "${GODOT_DIR:?}"; URL="https://github.com/godotengine/godot/releases/download/$GODOT"; T=$(mktemp -d); cd "$T"
get() { curl -fsSL --retry 4 -o "$1" "$URL/$1"; grep "  $1\$" SHA512-SUMS.txt | sha512sum -c -; }
curl -fsSL --retry 4 -O "$URL/SHA512-SUMS.txt"
for what in "$@"; do
  if [ "$what" = editor ]; then
    F="Godot_v${GODOT}_linux.x86_64"; get "$F.zip"; unzip -q "$F.zip"; ${SUDO-sudo} install -m 755 "$F" "${BIN:-/usr/local/bin}/godot"
  else
    D="$HOME/.local/share/godot/export_templates/$GODOT_DIR"; [ -f "$D/android_debug.apk" ] && continue
    F="Godot_v${GODOT}_export_templates.tpz"; get "$F"; mkdir -p "$D"
    unzip -qjo "$F" templates/android_debug.apk templates/android_release.apk templates/android_source.zip templates/version.txt -d "$D"; rm "$F"
  fi
done
