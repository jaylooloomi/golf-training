#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")"
if [ ! -f android/app/build.gradle.kts ]; then
  temp=$(mktemp -d)
  flutter create --no-pub --platforms=android --org com.jaylooloomi --project-name fairway "$temp/fairway"
  cp -R "$temp/fairway/android" .
  echo 'android {
    defaultConfig { minSdk = 24 }
    externalNativeBuild { cmake { path = file("../../native/CMakeLists.txt") } }
}' >> android/app/build.gradle.kts
fi
cp native/MainActivity.kt android/app/src/main/kotlin/com/jaylooloomi/fairway/
mkdir -p assets
cp ../viewer/*.mp4 ../viewer/audio/*.mp3 assets/
flutter pub get
if ! grep -q 'com.google.mlkit:pose-detection:' android/app/build.gradle.kts; then
  echo 'dependencies { implementation("com.google.mlkit:pose-detection:18.0.0-beta5") }' >> android/app/build.gradle.kts
fi
cp native/FieldTools.kt android/app/src/main/kotlin/com/jaylooloomi/fairway/
