#!/bin/bash
# Setup script for Claude Code cloud environments (Ubuntu 24.04, runs as root).
# Paste this into the environment's "Setup script" field.
# Keep total runtime under ~5 minutes, otherwise the environment snapshot is not cached.
# Network access: "Limited" with "Allow package managers" checked (covers Ubuntu archives, crates.io, npm, Go proxy).

set -uo pipefail
export DEBIAN_FRONTEND=noninteractive

log() { echo "[cloud-setup] $*"; }

# --- System packages ---------------------------------------------------------
log "apt: installing build dependencies"
apt-get update -qq
apt-get install -y -qq --no-install-recommends \
  build-essential pkg-config clang libclang-dev cmake \
  ffmpeg libavcodec-dev libavformat-dev libavutil-dev libavfilter-dev \
  libavdevice-dev libswscale-dev libswresample-dev \
  sqlite3 libsqlite3-dev \
  libwebkit2gtk-4.1-dev libgtk-3-dev libayatana-appindicator3-dev \
  librsvg2-dev libxdo-dev libssl-dev \
  libpipewire-0.3-dev libspa-0.2-dev libva-dev libdbus-1-dev \
  libx11-dev libxcb1-dev libxrandr-dev \
  mingw-w64 \
  || log "WARNING: apt install failed, some native builds may not work"

# --- Rust --------------------------------------------------------------------
# rustc and cargo are pre-installed. If rustup is available and can reach its
# servers, add the Windows GNU target so Windows-only code can be type-checked
# with `cargo check --target x86_64-pc-windows-gnu`. Failure is not fatal.
if command -v rustup >/dev/null 2>&1; then
  log "rust: adding x86_64-pc-windows-gnu target (optional)"
  timeout 120 rustup target add x86_64-pc-windows-gnu \
    || log "WARNING: could not add Windows target (rustup servers may not be on the allowlist)"
else
  log "rust: rustup not found, skipping Windows target"
fi

# --- Versions (useful in the session log) ------------------------------------
log "versions:"
rustc --version 2>/dev/null || true
cargo --version 2>/dev/null || true
go version 2>/dev/null || true
node --version 2>/dev/null || true
pnpm --version 2>/dev/null || true
ffmpeg -hide_banner -version 2>/dev/null | head -1 || true
sqlite3 --version 2>/dev/null || true

log "done"
exit 0
