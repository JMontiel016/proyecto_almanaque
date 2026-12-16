#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/aplicacion"
python3 ../herramientas/modelos.py
flutter pub get
mkdir -p build
dart compile js -O2 tool/web.dart -o "$PWD/build/kinex32.js"
gzip -9c build/kinex32.js > ../esp32/kinex/motor.gz
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --release --target-platform android-arm64 --no-pub
cp build/app/outputs/flutter-apk/app-release.apk ../Kinex32.apk
