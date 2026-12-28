set -eu
b=$(ls -d "$ANDROID_HOME"/build-tools/* |sort -V|tail -1)
a=$(ls -d "$ANDROID_HOME"/platforms/android-*/android.jar|sort -V|tail -1)
mkdir -p fixture/res/raw fixture/assets
cp viewer/straight.mp4 fixture/res/raw/shot.mp4
cp /tmp/{landscape,repeat,longclip}.mp4 fixture/res/raw/
cp fixture/res/raw/* fixture/assets/
cd fixture
cat > AndroidManifest.xml <<'XML'
<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="qa.field">
<uses-sdk android:minSdkVersion="26" android:targetSdkVersion="30"/>
<application android:label="Fixture" android:debuggable="true">
<provider android:name="qa.field.Source" android:authorities="qa.field" android:exported="false" android:grantUriPermissions="true"/>
<activity android:name="qa.field.Fixture" android:exported="true">
<intent-filter><action android:name="android.intent.action.GET_CONTENT"/><category android:name="android.intent.category.DEFAULT"/><category android:name="android.intent.category.OPENABLE"/><data android:mimeType="video/*"/></intent-filter>
<intent-filter><action android:name="android.media.action.VIDEO_CAPTURE"/><category android:name="android.intent.category.DEFAULT"/></intent-filter>
</activity></application></manifest>
XML
"$b/aapt" package -0 mp4 -f -I "$a" -M AndroidManifest.xml -S res -A assets -F fixture.apk
javac -source 8 -target 8 -cp "$a" -d . ../Fixture.java ../Source.java
"$b/d8" --lib "$a" --min-api 26 qa/field/*.class
zip -q fixture.apk classes.dex
keytool -genkeypair -alias qa -keystore /tmp/qa.jks -storepass testqa123 -keypass testqa123 -dname CN=QA -keyalg RSA
"$b/apksigner" sign --ks /tmp/qa.jks --ks-pass pass:testqa123 fixture.apk
