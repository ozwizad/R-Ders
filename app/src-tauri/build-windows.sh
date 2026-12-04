#!/usr/bin/env bash
# Linux'tan Windows x64 .exe çapraz derleme (tek komut): bash app/src-tauri/build-windows.sh
# Gerekenler: Rust (rustc/cargo) + hedef std'si, mingw-w64, nsis (isteğe bağlı), Node 22.
#   rustup target add x86_64-pc-windows-gnu      (static.rust-lang.org erişimi gerekir)
#   apt-get install -y mingw-w64 nsis
# Not: tauri-cli'nin --no-bundle çıktısı ham .exe'dir; NSIS kurulum paketi için nsis kurulu olmalı.
set -euo pipefail
cd "$(dirname "$0")/.."            # app/
TARGET=x86_64-pc-windows-gnu
export CARGO_TARGET_X86_64_PC_WINDOWS_GNU_LINKER=x86_64-w64-mingw32-gcc

command -v x86_64-w64-mingw32-gcc >/dev/null || { echo "mingw-w64 yok: apt-get install -y mingw-w64"; exit 1; }
rustc --print target-list | grep -qx "$TARGET"
if ! ls "$(rustc --print sysroot)/lib/rustlib/$TARGET/lib" >/dev/null 2>&1; then
  echo "Hedef std yok: rustup target add $TARGET"; exit 1
fi

[ -d node_modules ] || npm ci
npm run build                       # tsc + vite build -> dist/

# 1) Ham .exe
npx tauri build --target "$TARGET" --no-bundle
EXE="src-tauri/target/$TARGET/release/rders.exe"

# 2) Taşınabilir zip
OUT=src-tauri/target/release-out; mkdir -p "$OUT"
rm -f "$OUT/R-Ders-portable.zip"
( cd "$(dirname "$EXE")" && cp rders.exe R-Ders.exe && zip -9 -q "$OLDPWD/$OUT/R-Ders-portable.zip" R-Ders.exe && rm R-Ders.exe )

# 3) NSIS kurulum paketi (makensis varsa)
if command -v makensis >/dev/null; then
  npx tauri build --target "$TARGET" --bundles nsis --no-sign || echo "NSIS paketi başarısız (zip/exe yine de hazır)"
fi
ls -la "$EXE" "$OUT"/*.zip
