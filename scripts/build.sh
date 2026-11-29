#!/usr/bin/env bash
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
workspace="$(dirname "$repo")"

# The version this build reports and the name of its artifact both come from
# VERSION, so an image cannot name itself something other than what it holds.
version="$(tr -d '[:space:]' < "$repo/VERSION")"
image_name="skyward-malbec-$version.img"

source_img="$SOURCE_IMAGE"
stock_img="$STOCK_RECOVERY"
out="$OUT"
skip_hash="$SKIP_HASH_CHECK"

if [ -z "$source_img" ]; then
    source_img="$workspace/Skyward_yupei For TB376/skyward-v0.5.1-yupei.r1-yupei-OS4.0.12.0.XPZCNXM.img"
fi
if [ -z "$stock_img" ]; then
    stock_img="$workspace/images/recovery.img"
fi
if [ -z "$out" ]; then
    out="$repo/artifacts/$image_name"
fi
if [ -z "$skip_hash" ]; then
    skip_hash=0
fi

sha() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" | awk '{print $1}'
    else
        shasum -a 256 "$1" | awk '{print $1}'
    fi
}

known_source="6811d3ccc348b952454ae2ea43aade2ff66c0fc80651c0e6b432936d0872ee4b"
known_stock="8f62b2fe78b5187fa42fa14ed750beab26f9fb7da7aa0fc3df31c2ee6049d152"
src_sha="$(sha "$source_img")"
stock_sha="$(sha "$stock_img")"

if [ "$skip_hash" != "1" ]; then
    if [ "$src_sha" != "$known_source" ]; then
        echo "source image SHA256 is $src_sha, expected $known_source" >&2
        echo "set SKIP_HASH_CHECK=1 only for a deliberate different base" >&2
        exit 1
    fi
    if [ "$stock_sha" != "$known_stock" ]; then
        echo "stock recovery SHA256 is $stock_sha, expected $known_stock" >&2
        echo "set SKIP_HASH_CHECK=1 only for a deliberate different base" >&2
        exit 1
    fi
fi

echo "source $source_img"
echo "       $src_sha"
echo "stock  $stock_img"
echo "       $stock_sha"

mkdir -p "$repo/build" "$(dirname "$out")"

tool="$repo/tools/bin/skyward-pack-mini"
if [ ! -x "$tool" ]; then
    tool="$repo/tools/target/release/skyward-pack-mini"
    if [ ! -x "$tool" ]; then
        echo "building skyward-pack-mini from tools ..."
        (cd "$repo/tools" && cargo build --release)
        tool="$repo/tools/target/release/skyward-pack-mini"
    fi
fi

"$tool" extract --image "$source_img" --path "system/bin/recovery" --out "$repo/build/skyward-recovery"

# Skyward's release feed and its own version are constants in the binary, so
# they are rewritten here: the feed to this fork's releases, the version to
# the one in VERSION. Upstream's bytes are checked first by the patcher.
python3 "$repo/scripts/patch-skyward.py" --binary "$repo/build/skyward-recovery" --version "$version"

"$tool" extract --image "$source_img" --path "skyward/system-init" --out "$repo/build/system-init"

"$tool" recovery --stock "$stock_img" --binary "$repo/build/skyward-recovery" --system-init "$repo/build/system-init" --config "$repo/devices/malbec.toml" --font "$repo/resources/fonts/MiSansVF.ttf" --mono "$repo/resources/fonts/KirkMono-Regular.ttf" --mono-license "$repo/resources/fonts/KirkMono-OFL.txt" --overlay "$repo/overlay" --out "$out"

size="$(wc -c < "$out" | tr -d ' ')"
if [ "$size" != "104857600" ]; then
    echo "output size $size is not the 100 MiB recovery partition" >&2
    exit 1
fi

if [ "$(tail -c 64 "$out" | head -c 4)" != "AVBf" ]; then
    echo "output does not end in an AVB footer" >&2
    exit 1
fi

for name in "system/bin/recovery" "system/bin/skyward" "skyward/system-init" "skyward/device.toml"; do
    if ! "$tool" list --image "$out" | grep -q "$name"; then
        echo "output ramdisk lacks $name" >&2
        exit 1
    fi
done

out_sha="$(sha "$out")"
printf '%s  %s\n' "$out_sha" "$image_name" > "$(dirname "$out")/SHA256SUMS.txt"

echo ""
echo "built  $out"
echo "size   $size"
echo "sha256 $out_sha"
