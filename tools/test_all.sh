#!/usr/bin/env bash
set -euo pipefail

project_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$project_root"

if command -v godot >/dev/null 2>&1; then
  godot_bin="$(command -v godot)"
elif [[ -x /home/epi13/.local/bin/godot ]]; then
  godot_bin=/home/epi13/.local/bin/godot
else
  echo "Godot 4.7.1 is required." >&2
  exit 2
fi

python3 tools/generate_content.py --check
python3 tools/art_pipeline/generate_art.py --check
python3 tools/audio_pipeline/generate_audio.py --check
python3 tools/content_validation/validate_content.py
python3 tools/art_pipeline/validate_art.py
python3 tools/audio_pipeline/validate_audio.py

# These suites exercise real save-slot deletion, migration and quick saves.
# Keep every test profile separate from the player's native Godot data.
test_data="$(mktemp -d /tmp/IsoCastle-tests.XXXXXX)"
trap 'find "$test_data" -depth -delete' EXIT
export XDG_DATA_HOME="$test_data"
export XDG_CONFIG_HOME="$test_data/config"
export XDG_CACHE_HOME="$test_data/cache"
mkdir -p "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
test_log="$test_data/check.log"
# Canaries ensure even direct test scripts ignore a pre-existing player profile.
profile="$test_data/godot/app_userdata/IsoCastle/saves"
mkdir -p "$profile"
for slot in 0 4; do
  printf 'test canary %s\n' "$slot" > "$profile/slot_$slot.json"
done
# Importing the browser test runner's fonts as game assets can crash Godot.
if [[ -d node_modules && ! -e node_modules/.gdignore ]]; then
  touch node_modules/.gdignore
fi

run_godot_checked() {
  : > "$test_log"
  "$godot_bin" "$@" 2>&1 | tee "$test_log"
  if grep -Eq 'SCRIPT ERROR|Parse Error|ERROR:' "$test_log"; then
    echo "Godot reported an engine or script error." >&2
    return 1
  fi
}

run_godot_checked --headless --path . --import
run_godot_checked --headless --path . --script res://game/tests/test_runner.gd
run_godot_checked --headless --path . --script res://game/tests/smoke_test.gd
run_godot_checked --headless --path . --script res://game/tests/campaign_test.gd
for slot in 0 4; do
  if ! grep -qx "test canary $slot" "$profile/slot_$slot.json" || [[ -e "$profile/slot_$slot.json.bak" ]]; then
    echo "A test modified a player save slot outside its isolated profile" >&2
    exit 1
  fi
done
echo "ALL ISOCASTLE TESTS PASSED"
