#!/usr/bin/env bash
set -e

echo "Installing Flutter SDK 3.35.3 for Cloudflare Pages..."
if [ ! -d "$HOME/flutter" ]; then
  git clone --depth 1 --branch 3.35.3 https://github.com/flutter/flutter.git "$HOME/flutter"
fi
export PATH="$HOME/flutter/bin:$PATH"

flutter config --enable-web --no-analytics
flutter pub get
flutter build web --release --base-href "/" --no-web-resources-cdn --pwa-strategy=none --no-wasm-dry-run
rm -f build/web/canvaskit/*.symbols build/web/canvaskit/chromium/*.symbols
rm -f build/web/canvaskit/skwasm*
echo "Build complete at build/web"
