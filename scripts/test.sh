#!/usr/bin/env bash
# Çekirdek testleri (Mac'te, simülatörsüz) ve isteğe bağlı arayüz testleri.
#   scripts/test.sh          → yalnız çekirdek (swift test)
#   scripts/test.sh --ui     → çekirdek + simülatörde 5 arayüz testi
set -euo pipefail
cd "$(dirname "$0")/.."
(cd Core && swift test)
if [[ "${1:-}" == "--ui" ]]; then
  command -v xcodegen >/dev/null && xcodegen generate >/dev/null
  xcodebuild -project ReservLib.xcodeproj -scheme ReservLib \
    -destination "platform=iOS Simulator,name=${SIM:-iPhone 17}" test
fi
