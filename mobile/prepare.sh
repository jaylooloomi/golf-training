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
# Flutter's default release block signs with a per-machine debug certificate.
# Only the isolated signing job is allowed to produce a signed release.
gradle=android/app/build.gradle.kts
sed -i '/^[[:space:]]*signingConfig = signingConfigs.getByName("debug")[[:space:]]*$/d' "$gradle"
if grep -Eq '^[[:space:]]*signingConfig[[:space:]]*=' "$gradle"; then
  echo "Unexpected local signing configuration. Stop before building." >&2
  exit 1
fi
cp native/MainActivity.kt android/app/src/main/kotlin/com/jaylooloomi/fairway/
mkdir -p assets
cp ../viewer/*.mp4 ../viewer/audio/*.mp3 assets/
flutter pub get
if ! grep -q 'com.google.mlkit:pose-detection:' android/app/build.gradle.kts; then
  echo 'dependencies { implementation("com.google.mlkit:pose-detection:18.0.0-beta5") }' >> android/app/build.gradle.kts
fi
cp native/FieldTools.kt android/app/src/main/kotlin/com/jaylooloomi/fairway/
