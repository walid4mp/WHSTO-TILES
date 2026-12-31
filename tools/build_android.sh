#!/usr/bin/env bash
# Builds a debug-signed APK, or with "aab" the bundle for Google Play. Needs: godot, Android export templates, JDK 17+, ANDROID_HOME.
# The bundle is signed with your upload key: UPLOAD_KEYSTORE (file), UPLOAD_KEY_ALIAS and UPLOAD_KEYSTORE_PASSWORD. Never commit them.
set -euo pipefail
cd "$(dirname "$0")/.."; : "${ANDROID_HOME:?set ANDROID_HOME to the Android SDK}"
JAVA="${JAVA_HOME:-$(dirname "$(dirname "$(readlink -f "$(command -v javac || command -v java)")")")}"
KEY="$HOME/.android/debug.keystore"; mkdir -p build "$(dirname "$KEY")"
[ -f "$KEY" ] || keytool -genkeypair -keystore "$KEY" -storepass android -keypass android -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US" >/dev/null 2>&1
V=$(godot --version | cut -d. -f1,2); CFG="${XDG_CONFIG_HOME:-$HOME/.config}/godot"; mkdir -p "$CFG"
cat > "$CFG/editor_settings-$V.tres" <<CFGEOF
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/java_sdk_path = "$JAVA"
export/android/android_sdk_path = "$ANDROID_HOME"
export/android/debug_keystore = "$KEY"
export/android/debug_keystore_user = "androiddebugkey"
export/android/debug_keystore_pass = "android"
CFGEOF
# Gradle project from Godot's own template, plus our Java ad bridge.
VER=$(godot --version | cut -d. -f1-3); case "$VER" in *.stable) ;; *) VER="$V.stable";; esac
T="$HOME/.local/share/godot/export_templates/$VER"
if [ "$(cat android/.build_version 2>/dev/null)" != "$VER" ]; then
  rm -rf android/build; mkdir -p android/build; unzip -qo "$T/android_source.zip" -d android/build
  touch android/build/.gdignore; chmod +x android/build/gradlew; printf '%s' "$VER" > android/.build_version
fi
rm -rf android/build/src/main/java/com/whsto; cp -r addons/whsto_ads/java/com android/build/src/main/java/
export GODOT_ANDROID_KEYSTORE_DEBUG_PATH="$KEY" GODOT_ANDROID_KEYSTORE_DEBUG_USER=androiddebugkey GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD=android
godot --headless --import >/dev/null 2>&1 || true
if [ "${1:-}" = aab ]; then
  export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="${UPLOAD_KEYSTORE:?}" GODOT_ANDROID_KEYSTORE_RELEASE_USER="${UPLOAD_KEY_ALIAS:?}" GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="${UPLOAD_KEYSTORE_PASSWORD:?}"
  godot --headless --export-release "Android Store" build/whsto-tiles.aab; jarsigner -verify build/whsto-tiles.aab | head -2; ls -l build/whsto-tiles.aab; exit 0
fi
godot --headless --export-debug Android build/whsto-tiles-debug.apk
BT=$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -1)
"$BT/apksigner" verify --verbose build/whsto-tiles-debug.apk | head -4
"$BT/aapt" dump badging build/whsto-tiles-debug.apk | grep -E '^(package|sdkVersion|targetSdkVersion|application-label:|native-code|uses-permission)'
