#!/usr/bin/env bash
# Run the exact ARM64 preview under Android 14's ARM translation on a disposable AVD.
set -euo pipefail

if [[ $# != 3 ]]; then
  echo "usage: $0 APK SHA256 NEW_REPORT_DIRECTORY" >&2
  exit 2
fi
apk="$1"
digest="$2"
report="$3"
if [[ ! "$digest" =~ ^[[:xdigit:]]{64}$ ]]; then
  echo "Expected a SHA-256 digest before starting the emulator" >&2
  exit 2
fi
if [[ -L "$apk" || ! -s "$apk" || ! -f "$apk" ]]; then
  echo "Expected an ordinary APK file before starting the emulator" >&2
  exit 1
fi
actual="$(sha256sum < "$apk")"
if [[ "${actual%% *}" != "${digest,,}" ]]; then
  echo "APK does not match the supplied SHA-256" >&2
  exit 1
fi
tools_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:?Set ANDROID_HOME to a prepared SDK}}"
image="system-images/android-34/google_apis/x86_64"
emulator="$sdk/emulator/emulator"
adb="$sdk/platform-tools/adb"
test -x "$emulator"
test -x "$adb"
test -s "$sdk/$image/system.img"
# Check all loopback ports before starting or stopping an adb server.
port="${RM_ANDROID_EMULATOR_PORT:-5578}"
export ANDROID_ADB_SERVER_PORT="${RM_ANDROID_ADB_PORT:-5041}"
python3 - "$port" "$ANDROID_ADB_SERVER_PORT" <<'PYTHON'
from contextlib import ExitStack
import socket
import sys

try:
    console, adb = map(int, sys.argv[1:])
    if not 5554 <= console <= 5682 or console % 2 or not 1024 <= adb <= 65535:
        raise ValueError("select an even emulator port in 5554-5682 and an adb port above 1023")
    with ExitStack() as sockets:
        for port in (console, console + 1, adb):
            sockets.enter_context(socket.socket()).bind(("127.0.0.1", port))
except (OSError, ValueError) as error:
    sys.exit(f"Cannot reserve the emulator and adb loopback ports: {error}")
PYTHON
mkdir "$report"
report="$(cd -- "$report" && pwd)"
state="$(mktemp -d)"
export HOME="$state/home"
export ANDROID_USER_HOME="$HOME/.android"
export ANDROID_EMULATOR_HOME="$ANDROID_USER_HOME"
export ANDROID_AVD_HOME="$ANDROID_USER_HOME/avd"
export ANDROID_HOME="$sdk" ANDROID_SDK_ROOT="$sdk"
serial="emulator-$port"
gpu="${RM_ANDROID_GPU:-swangle}"
avd="$ANDROID_AVD_HOME/rm-api34.avd"
emulator_pid=""
cleanup() {
  if [[ -n "$emulator_pid" ]]; then
    timeout 8 "$adb" -s "$serial" emu kill >/dev/null 2>&1 || true
    kill "$emulator_pid" 2>/dev/null || true
    wait "$emulator_pid" 2>/dev/null || true
  fi
  timeout 8 "$adb" kill-server >/dev/null 2>&1 || true
  if [[ -f "$state/emulator.log" ]]; then
    sed -e '/Sending adb public key/d' -e '/androidboot\.qemu\.adb\.pubkey=/d' \
      "$state/emulator.log" > "$report/emulator.log"
  fi
  rm -rf -- "$state"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# The headless runner still gives Android and Godot a graphical GLES surface.
mkdir -p "$avd"
cat > "$ANDROID_AVD_HOME/rm-api34.ini" <<EOF
avd.ini.encoding=UTF-8
path=$avd
target=android-34
EOF
cat > "$avd/config.ini" <<EOF
AvdId=rm-api34
abi.type=x86_64
disk.dataPartition.size=4G
hw.cpu.arch=x86_64
hw.gpu.enabled=yes
hw.lcd.density=320
hw.lcd.height=1280
hw.lcd.width=720
image.sysdir.1=$image/
tag.id=google_apis
target=android-34
EOF
"$emulator" -version > "$report/emulator-version.txt"
"$emulator" -accel-check > "$report/acceleration.txt"
cp "$sdk/$image/source.properties" "$report/system-image.properties"
"$adb" start-server
"$emulator" -avd rm-api34 -accel on -port "$port" -no-window -no-audio -no-snapshot \
  -camera-back none -camera-front none -gpu "$gpu" -cores 4 -memory 3072 \
  > "$state/emulator.log" 2>&1 &
emulator_pid="$!"
timeout 120 "$adb" -s "$serial" wait-for-device
boot=""
for _ in {1..120}; do
  kill -0 "$emulator_pid"
  boot="$(timeout 5 "$adb" -s "$serial" shell getprop sys.boot_completed | tr -d '\r')"
  [[ "$boot" != 1 ]] || break
  sleep 1
done
test "$boot" = 1
printf 'renderer requested: %s\n' "$gpu" > "$report/emulator-profile.txt"

# Skip only Android's first-run immersive-mode system tip in this disposable emulator.
timeout 10 "$adb" -s "$serial" shell wm dismiss-keyguard
timeout 10 "$adb" -s "$serial" shell settings put secure immersive_mode_confirmations confirmed
package=com.wsw12321.rmsimulator
probe() {
  python3 "$tools_dir/check_android_runtime.py" --adb "$adb" --serial "$serial" \
    --apk "$apk" --sha256 "$digest" --timeout 120 "$@"
}
probe --output "$report/fresh"
timeout 10 "$adb" -s "$serial" shell run-as "$package" touch files/rm-emulator-qa-sentinel
probe --replace --output "$report/replace"
timeout 10 "$adb" -s "$serial" shell run-as "$package" ls files/rm-emulator-qa-sentinel \
  > "$report/retained.txt"
