#!/bin/bash
set -euo pipefail
umask 077
for key in TEAM_ID ASC_KEY_ID ASC_ISSUER_ID ASC_KEY_BASE64 CERT_BASE64 CERT_PASSWORD PROFILE_BASE64; do
  if [[ -z "${!key:-}" ]]; then echo "::error::Missing testflight setting $key"; exit 1; fi
done
[[ $TEAM_ID =~ ^[A-Z0-9]{10}$ && $ASC_KEY_ID =~ ^[A-Z0-9]{10}$ && $ASC_ISSUER_ID =~ ^[a-fA-F0-9-]{36}$ ]] || { echo 'Invalid Apple identifiers'; exit 1; }
tmp=$(mktemp -d "$RUNNER_TEMP/golf.XXXXXX")
chain="$tmp/signing.keychain-db"
profile=''
cleanup() {
  if [[ -n $profile ]]; then rm -f "$profile"; fi
  security delete-keychain "$chain" >/dev/null 2>&1 || true
  rm -rf "$tmp"
}
trap cleanup EXIT
api="$tmp/AuthKey_$ASC_KEY_ID.p8"
printf %s "$ASC_KEY_BASE64" | base64 -D > "$api"
printf %s "$CERT_BASE64" | base64 -D > "$tmp/cert.p12"
printf %s "$PROFILE_BASE64" | base64 -D > "$tmp/app.mobileprovision"
security cms -D -i "$tmp/app.mobileprovision" > "$tmp/profile.plist"
password=$(openssl rand -hex 24)
security create-keychain -p "$password" "$chain"
security set-keychain-settings -lut 3600 "$chain"
security unlock-keychain -p "$password" "$chain"
security import "$tmp/cert.p12" -k "$chain" -P "$CERT_PASSWORD" -T /usr/bin/codesign
unset CERT_PASSWORD CERT_BASE64 PROFILE_BASE64 ASC_KEY_BASE64
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$chain" >/dev/null
security list-keychains -d user -s "$chain" "$HOME/Library/Keychains/login.keychain-db"
security find-identity -v -p codesigning "$chain" > "$tmp/identities"
python3 - "$tmp" <<'PY'
import datetime, hashlib, os, pathlib, plistlib, sys, uuid
tmp = pathlib.Path(sys.argv[1])
p = plistlib.loads((tmp/'profile.plist').read_bytes())
team = os.environ['TEAM_ID']
app = 'com.jaylooloomi.GolfTraining'
ent = p['Entitlements']
if team not in p['TeamIdentifier'] or ent['application-identifier'] != team+'.'+app:
    sys.exit('Check Team ID and exact App ID in provisioning profile')
if p['ExpirationDate'] <= datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None):
    sys.exit('Provisioning profile expired')
if 'ProvisionedDevices' in p or p.get('ProvisionsAllDevices') or not ent.get('beta-reports-active'):
    sys.exit('Use an App Store Connect distribution profile')
identities = (tmp/'identities').read_text()
fingerprints = [hashlib.sha1(c).hexdigest().upper() for c in p['DeveloperCertificates']]
cert = next((f for f in fingerprints if f in identities), None)
if not cert:
    sys.exit('No matching valid distribution identity in P12 and profile')
uid = str(uuid.UUID(p['UUID'])).upper()
(tmp/'uuid').write_text(uid)
options = dict(method='app-store-connect', destination='upload', teamID=team,
               signingStyle='manual', signingCertificate=cert, provisioningProfiles={app:uid},
               manageAppVersionAndBuildNumber=False, testFlightInternalTestingOnly=True)
(tmp/'ExportOptions.plist').write_bytes(plistlib.dumps(options))
PY
uid=$(cat "$tmp/uuid")
dir="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
mkdir -p "$dir"
profile="$dir/$uid.mobileprovision"
cp "$tmp/app.mobileprovision" "$profile"
build="$GITHUB_RUN_NUMBER.$GITHUB_RUN_ATTEMPT"
xcodebuild -project ios/GolfTraining.xcodeproj -scheme GolfTraining -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$tmp/Golf.xcarchive" \
  DEVELOPMENT_TEAM="$TEAM_ID" CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="Apple Distribution" \
  PROVISIONING_PROFILE_SPECIFIER="$uid" CURRENT_PROJECT_VERSION="$build" archive
xcodebuild -exportArchive -archivePath "$tmp/Golf.xcarchive" -exportPath "$tmp/export" \
  -exportOptionsPlist "$tmp/ExportOptions.plist" -authenticationKeyPath "$api" \
  -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID"
echo "Uploaded build $build. Check processing in App Store Connect." >> "$GITHUB_STEP_SUMMARY"
