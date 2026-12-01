#!/usr/bin/env bash
# Only called by the isolated GitHub-hosted Ubuntu comparison job.
set -euo pipefail

runner_temp=$1
repo=$(pwd -P)
work="$(mktemp -d "$runner_temp/rm-mingw-lab.XXXXXX")"
engine="$work/godot-source"
toolchain="$work/mingw"
logs="$runner_temp/rm-mingw-build-logs"
out="$runner_temp/rm-mingw-experiment"
mkdir -p "$toolchain/bin" "$logs" "$out" "$work/editor"
engine_sha=77dcf97d82cbfe4e4615475fa52ca03da645dbd8
gcc_pkg='13.2.0-6ubuntu1+26.1'
target='x86_64-w64-mingw32'
exe_name='rmuc-tactics-lab-godot-windows-x86_64.exe'
zip_name='rmuc-tactics-lab-godot-windows-x86_64.zip'

# The actual compiler is pinned, and its POSIX threading model is checked.
# This installs host tooling on the disposable runner only.
sudo apt-get update -qq
sudo apt-get install -y --no-install-recommends \
  "gcc-mingw-w64-x86-64-posix=$gcc_pkg" \
  "g++-mingw-w64-x86-64-posix=$gcc_pkg" \
  binutils-mingw-w64-x86-64 mingw-w64-x86-64-dev
for p in gcc-mingw-w64-x86-64-posix g++-mingw-w64-x86-64-posix; do
  test "$(dpkg-query -W --showformat='${Version}' "$p")" = "$gcc_pkg"
done
for cmd in gcc g++ gcc-ar gcc-ranlib; do
  tool="/usr/bin/$target-$cmd-posix"
  test -x "$tool"
  printf '#!/bin/sh\nexec "%s" "$@"\n' "$tool" > "$toolchain/bin/$target-$cmd"
  chmod +x "$toolchain/bin/$target-$cmd"
done
for cmd in as ar ranlib ld nm strip windres objcopy objdump; do
  tool="/usr/bin/$target-$cmd"
  test -x "$tool"
  ln -s "$tool" "$toolchain/bin/$target-$cmd"
done
export MINGW_PREFIX="$toolchain"
export PATH="$toolchain/bin:$PATH"
"$target-g++" -v >"$logs/compiler.txt" 2>&1
grep -F 'Thread model: posix' "$logs/compiler.txt"
# Ubuntu's MinGW driver reports a vendor string such as "13-posix".
# The exact compiler version is already verified through dpkg above.
grep '^gcc version ' "$logs/compiler.txt"
test "$("$target-g++" -dumpmachine)" = "$target"
cat >"$work/threads.cpp" <<'EOF'
#include <condition_variable>
#include <mutex>
#include <thread>
int main() {
    std::mutex lock;
    std::condition_variable signal;
    std::thread worker([&] { std::lock_guard<std::mutex> hold(lock); signal.notify_one(); });
    worker.join();
}
EOF
"$target-g++" -std=c++17 -static -O2 "$work/threads.cpp" -o "$work/threads.exe"
"$target-objdump" -f "$work/threads.exe" | grep -F 'pei-x86-64'
printf 'MINGW_POSIX_PREFLIGHT_OK package=%s\n' "$gcc_pkg"

git clone --quiet --depth 1 --branch 4.3-stable https://github.com/godotengine/godot.git "$engine"
test "$(git -C "$engine" rev-parse HEAD)" = "$engine_sha"
python -m pip install --disable-pip-version-check --no-deps --only-binary=:all: 'SCons==4.8.1'
scons --version | tee "$logs/scons-version.txt"
jobs=$(nproc); if ((jobs>4)); then jobs=4; fi
(
  cd "$engine"
  scons platform=windows target=template_release arch=x86_64 use_mingw=yes use_llvm=no \
    use_static_cpp=yes production=yes lto=none debug_symbols=no "-j$jobs"
) 2>&1 | tee "$logs/godot-build.txt"
if grep -q '^Using LTO:' "$logs/godot-build.txt"; then
  echo 'Experimental compiler unexpectedly enabled LTO' >&2
  exit 1
fi
template="$engine/bin/godot.windows.template_release.x86_64.exe"
test -s "$template"
"$target-objdump" -f "$template" | grep -F 'pei-x86-64'
"$target-objdump" -p "$template" > "$logs/template-pe.txt"
if grep -Ei 'DLL Name:.*(libstdc[+][+]|libgcc_s|libwinpthread)' "$logs/template-pe.txt"; then
  echo 'Experimental application unexpectedly depends on a MinGW runtime sidecar' >&2
  exit 1
fi
echo "MINGW_TEMPLATE_BUILD_OK sha256=$(sha256sum "$template" | cut -d' ' -f1)"

# Repack exact game resources with the unmodified 4.3 official Linux editor.
editor_sha='fd52bb4ba8acc30ca5accd1c566d470ad7282f891ccc0995dfafabcf92bcf76280ce182bf9d80ebd885f3ed2165d01e1fc3f2928436b15498dfbd98656c2a45a'
editor_zip="$work/editor.zip"
editor_url='https://github.com/godotengine/godot/releases/download/4.3-stable/Godot_v4.3-stable_linux.x86_64.zip'
curl --fail --silent --show-error --location --retry 3 --output "$editor_zip" "$editor_url"
printf '%s  %s\n' "$editor_sha" "$editor_zip" | sha512sum --check
unzip -q "$editor_zip" -d "$work/editor"
editor="$work/editor/Godot_v4.3-stable_linux.x86_64"
chmod +x "$editor"
"$editor" --version | tee "$logs/editor-version.txt" | grep -F '4.3.stable.official.77dcf97d8'
export HOME="$work/home" XDG_DATA_HOME="$work/data" XDG_CONFIG_HOME="$work/config" XDG_CACHE_HOME="$work/cache"
templates="$XDG_DATA_HOME/godot/export_templates/4.3.stable"
mkdir -p "$HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME" "$templates"
cp "$template" "$templates/windows_release_x86_64.exe"
"$editor" --headless --audio-driver Dummy --path "$repo/godot" --editor --import --quit 2>&1 | tee "$logs/import.txt"
"$editor" --headless --audio-driver Dummy --path "$repo/godot" --export-release Windows "$out/$exe_name" 2>&1 | tee "$logs/export.txt"
if grep -nE '^(ERROR:|SCRIPT ERROR:|USER ERROR:)' "$logs/import.txt" "$logs/export.txt"; then
  exit 1
fi
(
  cd "$out"
  zip -q "$zip_name" "$exe_name"
  sha256sum "$exe_name" "$zip_name" > SHA256SUMS.txt
  sha256sum -c SHA256SUMS.txt
)
python "$repo/tools/check_windows_game_export.py" "$out/$zip_name" "$out/SHA256SUMS.txt" \
  --logs "$logs" --inspect-only
{
  printf 'engine_source=%s\ncompiler_package=%s\nofficial_editor_sha512=%s\n' "$engine_sha" "$gcc_pkg" "$editor_sha"
  printf 'template_sha256=%s\n' "$(sha256sum "$template" | cut -d' ' -f1)"
  printf 'game_commit=%s\n' "$(git -C "$repo" rev-parse HEAD)"
  cat "$out/SHA256SUMS.txt"
  dpkg-query -W gcc-mingw-w64-x86-64-posix g++-mingw-w64-x86-64-posix \
    mingw-w64-x86-64-dev binutils-mingw-w64-x86-64
} | tee "$out/build-provenance.txt"
