#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

cd "$(dirname "$0")"

MODE="${1:-debug}"
case "$MODE" in
	debug)
		CARGO_FLAGS=()
		;;
	release)
		CARGO_FLAGS=(--release)
		;;
	*)
		echo "Usage: $0 [debug|release]" >&2
		exit 2
		;;
esac

# /storage is noexec on Android/Termux, so keep build outputs on /data.
export CARGO_TARGET_DIR="${STRIKE_RUST_TARGET_DIR:-/data/data/com.termux/files/usr/tmp/opencode/strike-target}"
LIB_DIR="$CARGO_TARGET_DIR/$MODE"

cargo build "${CARGO_FLAGS[@]}"

LOCAL_DIR="$HOME/.local/share/strike_rust"
mkdir -p "$LOCAL_DIR"
cp "$LIB_DIR/libstrike_rust.so" "$LOCAL_DIR/libstrike_rust.so"

if [ "$MODE" = "release" ]; then
	mkdir -p ../addons/strike_rust/bin
	cp "$LIB_DIR/libstrike_rust.so" ../addons/strike_rust/bin/libstrike_rust.so
fi

echo "Built $MODE library: $LIB_DIR/libstrike_rust.so"
