#!/usr/bin/env bash
# The hosted half of tools/e2e.sh: the two-mod game, because this port cannot load
# without its parent.
#
# Sourced by tools/e2e.sh only when LAUNCHER is set (the GitHub Actions e2e job). The
# workflow builds a one-mod game from this branch (`template-pipeline.yml` runs
# `native-build "$PWD"`), but Refined Storage owns the network, the controller and the
# disk drives this add-on binds to: a one-mod game answers `Unknown block type
# 'refinedstorage:controller'` and every network assertion dies at its first setup
# (run 49915850307 is the measured case). The template has no dependency-install step
# and is outside this port's write ownership, so the pair is built here, in the port's
# own harness, the way tools/build-game.sh builds it on a dev box: one bundle folder
# holding both mod trees, one `native-build <folder>`, then the newest version that
# carries both is exported and becomes GAME/CTL.
#
# The parent tree is the registry's released package (AdLf0208/refined_storage),
# unpacked at run time: a hosted workspace only carries this port's bytes, and the
# parent is a sibling port that is read here, never edited. Its main lags the pin and
# its hosted branch may be another slice's in-flight tree, so the released .hmod
# (digest recorded below) is the stable source.

# The parent at this pin, as the registry ships it: AdLf0208/refined_storage release
# `refinedstorage-0.2.28` (the .hmod is a zip carrying the mod's source tree and its
# horizon-mod.toml, which names this campaign pin). Its `main` lags the pin (0.2.23 at
# 11cd443) and its hosted branch tip is another slice's in-flight tree (measured
# 2026-12-17 21:39: E0308 in refinedstorage/src/support.rs), so neither is a stable
# source; the released package is, and its digest is the registry's own.
PARENT_VERSION=0.2.28
PARENT_SHA256=8aa88319c6176d169fc69a72ca53bca9cebc20411c148c02e0e0b0e4031555e1
PARENT_URL=https://github.com/AdLf0208/refined_storage/releases/download/refinedstorage-$PARENT_VERSION/refinedstorage.hmod

hosted_parent() { # <pin> -> prints the parent checkout
    local pin=$1 parent=$E2E_TMP/parent-refinedstorage
    local archive=$E2E_TMP/refinedstorage-$PARENT_VERSION.hmod
    if [ ! -f "$archive" ] || ! printf '%s  %s\n' "$PARENT_SHA256" "$archive" | sha256sum -c --quiet - 2>/dev/null; then
        curl -fsSL -o "$archive" "$PARENT_URL" \
            || { echo "FAIL: cannot download the parent package ($PARENT_URL)" >&2; return 1; }
    fi
    printf '%s  %s\n' "$PARENT_SHA256" "$archive" | sha256sum -c --quiet - \
        || { echo "FAIL: $archive does not match the recorded sha256 $PARENT_SHA256" >&2; return 1; }
    rm -rf "$parent"
    mkdir -p "$parent"
    unzip -q "$archive" -d "$parent" || { echo "FAIL: cannot unpack $archive" >&2; return 1; }
    grep -q "^horizon = \"$pin\"" "$parent/horizon-mod.toml" \
        || { echo "FAIL: the parent package is not at pin $pin ($(grep -m1 '^horizon = ' "$parent/horizon-mod.toml"))" >&2; return 1; }
    printf '%s\n' "$parent"
}

hosted_prepare_two_mod() {
    local pin pin7 tag d bundle parent versions export_dir export_root f
    pin=$(python3 -c "import tomllib;print(tomllib.load(open('$PORT/horizon-mod.toml','rb'))['native']['horizon'])")
    pin7=${pin:0:7}
    export_root=$(dirname "$GAME")
    [ -f "$export_root/native-mods.json" ] || return 0
    if python3 - "$export_root/native-mods.json" <<'PY'
import json, sys
mods = {m["id"] for m in json.load(open(sys.argv[1])).get("mods", [])}
sys.exit(0 if "refinedstorage" in mods else 1)
PY
    then
        echo "  the hosted game already carries the parent (refinedstorage)"
        return 0
    fi
    [ -n "${HOSTED_DATA_HOME:-}" ] || { echo "FAIL: XDG_DATA_HOME is unset on a hosted run" >&2; return 1; }
    E2E_TMP=${E2E_TMP:-/tmp/opencode}
    mkdir -p "$E2E_TMP"
    parent=$(hosted_parent "$pin") || return 1
    bundle=$E2E_TMP/two-mod-bundle
    rm -rf "$bundle"
    mkdir -p "$bundle/refinedstorage" "$bundle/refinedtypes"
    rsync -a --exclude .git --exclude .horizon --exclude target --exclude '*.hmod' --exclude '*.hnmod' \
        "$parent/" "$bundle/refinedstorage/" \
        || { echo "FAIL: rsync of the parent tree failed" >&2; return 1; }
    rsync -a --exclude .git --exclude .horizon --exclude target --exclude '*.hmod' --exclude '*.hnmod' \
        "$PORT/" "$bundle/refinedtypes/" \
        || { echo "FAIL: rsync of this port failed" >&2; return 1; }
    echo "  native-build of the pair (the parent is a runtime dependency, not a dev mod)"
    if ! env -u HORIZON_HOME -u HORIZON_LAUNCHER_HOME \
            XDG_DATA_HOME="$HOSTED_DATA_HOME" XDG_CONFIG_HOME="$HOSTED_CONFIG_HOME" \
            "$LAUNCHER" native-build "$bundle" --instance "${HORIZON_E2E_INSTANCE:-e2e}" \
            --trust-native-code --json > "$E2E_TMP/native-build-two-mod.log" 2>&1; then
        tail -n 30 "$E2E_TMP/native-build-two-mod.log" >&2
        echo "FAIL: the launcher could not build the two-mod pair" >&2
        return 1
    fi
    versions=$HOSTED_DATA_HOME/horizon-launcher/versions
    tag=""
    for d in $(ls -1dt "$versions"/native-"$pin7"-* 2>/dev/null); do
        if python3 - "$d/native-mods.json" <<'PY'
import json, sys
mods = {m["id"] for m in json.load(open(sys.argv[1])).get("mods", [])}
sys.exit(0 if {"refinedstorage", "refinedtypes"} <= mods else 1)
PY
        then
            tag=$(basename "$d")
            break
        fi
    done
    [ -n "$tag" ] || { echo "FAIL: native-build reported success but no version carries both mods" >&2; return 1; }
    export_dir=$E2E_TMP/two-mod-export
    rm -rf "$export_dir"
    mkdir -p "$export_dir"
    for f in "$versions/$tag"/horizon-client "$versions/$tag"/horizon-ctl "$versions/$tag"/lib*.so \
             "$versions/$tag"/horizon-wasm-std.wasm "$versions/$tag"/research-lock.json "$versions/$tag"/PLAY.txt; do
        [ -e "$f" ] && cp -a "$f" "$export_dir/"
    done
    cp -a "$versions/$tag/horizon-native-mods" "$export_dir/"
    cp -a "$versions/$tag/native-mods.json" "$export_dir/"
    GAME=$export_dir/horizon-client
    CTL=$export_dir/horizon-ctl
    echo "  the hosted pair: $tag -> $export_dir"
    python3 -c "import json;print('  carries:', ', '.join(m['id']+' '+m['version'] for m in json.load(open('$export_dir/native-mods.json'))['mods']))"
}
