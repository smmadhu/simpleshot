#!/bin/zsh
# Builds a signed, notarized, stapled SimpleShot DMG for a GitHub release.
#
#   build (own scratch folder) → .app → sign (Developer ID, hardened runtime, timestamp)
#   → verify → styled DMG (tools/make-dmg.sh, signed) → notarize → staple → Gatekeeper check
#   → SHA-256. It never tags, pushes, or publishes; do that after reviewing dist/.
#
# Usage: tools/release.sh                 release the committed working tree
#        tools/release.sh --no-notarize   stop after the signed DMG (no upload to Apple)
#        tools/release.sh --allow-dirty   allow uncommitted changes (for test builds only)
# Env:   SIGN_IDENTITY   default: the first "Developer ID Application" identity in the keychain
#        NOTARY_PROFILE  default: notary  (xcrun notarytool store-credentials <name> …)
#        NOTARY_KEY, NOTARY_KEY_ID, NOTARY_ISSUER  App Store Connect API key file + ids instead of
#                        a keychain profile (used by .github/workflows/release.yml)
#
# The version is CFBundleShortVersionString in Resources/Info.plist; the build number written into
# the app's copy is a date stamp.
set -euo pipefail
here=${0:A:h:h}
name="SimpleShot"
scratch="$HOME/Library/Developer/$name/release-build"
dist="$here/dist"
notarize=1
allow_dirty=0
for arg in "$@"; do
  case $arg in
    --no-notarize) notarize=0 ;;
    --allow-dirty) allow_dirty=1 ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done

step() { print -P "\n%B==> $*%b"; }
fail() { echo "release: $*" >&2; exit 1; }

# ---------------------------------------------------------------- preflight
step "Preflight"
cd "$here"
commit=$(git rev-parse --short HEAD)
if [[ -n "$(git status --porcelain --untracked-files=no)" ]]; then
  if (( allow_dirty )); then
    echo "warning: uncommitted changes; this build is for testing, not for publishing"
    commit="$commit-dirty"
  else
    git status --short --untracked-files=no
    fail "commit or stash changes first (or pass --allow-dirty for a test build)"
  fi
fi
plist="Resources/Info.plist"
version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$plist")
bundle_id=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$plist")
build_number=$(date +%Y%m%d%H%M)

identity="${SIGN_IDENTITY:-}"
if [[ -z $identity ]]; then
  identity=$(security find-identity -v -p codesigning 2>/dev/null \
    | grep -m1 -o '"Developer ID Application: [^"]*"' | tr -d '"' || true)
fi
[[ $identity == "Developer ID Application:"* ]] || fail "no valid Developer ID Application identity in the keychain"
profile="${NOTARY_PROFILE:-notary}"
if [[ -n ${NOTARY_KEY:-} || -n ${NOTARY_KEY_ID:-} || -n ${NOTARY_ISSUER:-} ]]; then
  [[ -f ${NOTARY_KEY:-} && -n ${NOTARY_KEY_ID:-} && -n ${NOTARY_ISSUER:-} ]] \
    || fail "set all of NOTARY_KEY (file), NOTARY_KEY_ID and NOTARY_ISSUER"
  auth=(--key "$NOTARY_KEY" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER")
  auth_label="API key $NOTARY_KEY_ID"
else
  auth=(--keychain-profile "$profile")
  auth_label="keychain profile $profile"
fi
if (( notarize )); then
  xcrun notarytool history "${auth[@]}" >/dev/null 2>&1 \
    || fail "notarization credentials do not work ($auth_label)"
fi
echo "version $version ($build_number) · $bundle_id · commit $commit"
echo "identity: $identity"
(( notarize )) && echo "notarization: $auth_label" || echo "notarization: skipped (--no-notarize)"

# ---------------------------------------------------------------- build
step "Build (release)"
build_log=$(mktemp)
if ! swift build -c release --package-path "$here" --scratch-path "$scratch" >"$build_log" 2>&1; then
  grep -E "error" "$build_log" | head -20; rm -f "$build_log"; fail "build failed"
fi
if grep -q "warning:" "$build_log"; then
  grep "warning:" "$build_log" | sort -u | head -20; rm -f "$build_log"; fail "build has warnings; fix them first"
fi
rm -f "$build_log"
bin="$scratch/release/$name"
[[ -x $bin ]] || fail "no binary at $bin"

# Privacy check: a release binary must not carry home-folder paths of this Mac.
if strings "$bin" | grep -q "/Users/"; then
  strings "$bin" | grep "/Users/" | sort -u | head -5
  fail "the binary contains /Users/ paths"
fi

# ---------------------------------------------------------------- bundle
step "Assemble $name.app"
if [[ ! -f Resources/AppIcon.icns || tools/make_icon.swift -nt Resources/AppIcon.icns ]]; then
  swift tools/make_icon.swift Resources/AppIcon.icns
fi
stage="$scratch/stage"
app="$stage/$name.app"
rm -rf "$stage"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/$name"
cp "$plist" "$app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $build_number" "$app/Contents/Info.plist"
plutil -lint -s "$app/Contents/Info.plist"
cp -X Resources/AppIcon.icns "$app/Contents/Resources/"
cp -R -X Resources/Fonts "$app/Contents/Resources/Fonts"
xattr -cr "$app"

# ---------------------------------------------------------------- sign
step "Sign (Developer ID, hardened runtime, timestamp)"
codesign --force --options runtime --timestamp --sign "$identity" "$app"
codesign --verify --deep --strict --verbose=2 "$app" 2>&1 | sed 's/^/  /'
details=$(codesign -dv --verbose=2 "$app" 2>&1)
grep -q "Identifier=$bundle_id" <<<"$details" || fail "signed identifier is not $bundle_id"
grep -q "flags=.*runtime" <<<"$details" || fail "hardened runtime is not enabled"
grep -q "^Timestamp=" <<<"$details" || fail "signature has no secure timestamp"
grep -E "^(Authority=Developer ID Application|TeamIdentifier|Timestamp)" <<<"$details" | sed 's/^/  /'

# ---------------------------------------------------------------- DMG
step "Package DMG"
SIGN_IDENTITY="$identity" "$here/tools/make-dmg.sh" "$app"
dmg="$dist/$name-$version.dmg"
[[ -f $dmg ]] || fail "no DMG at $dmg"
codesign --verify --verbose=2 "$dmg" 2>&1 | sed 's/^/  /'

# ---------------------------------------------------------------- notarize
if (( notarize )); then
  step "Notarize (Apple; usually 1–10 minutes)"
  result=$(xcrun notarytool submit "$dmg" "${auth[@]}" --wait --output-format json)
  submission=$(/usr/bin/python3 -I -c 'import json,sys; print(json.load(sys.stdin).get("id",""))' <<<"$result")
  notary_status=$(/usr/bin/python3 -I -c 'import json,sys; print(json.load(sys.stdin).get("status",""))' <<<"$result")
  echo "  submission $submission: $notary_status"
  if [[ $notary_status != "Accepted" ]]; then
    [[ -n $submission ]] && xcrun notarytool log "$submission" "${auth[@]}" || true
    fail "notarization was not accepted"
  fi

  step "Staple"
  for attempt in 1 2 3; do
    xcrun stapler staple "$dmg" && break
    (( attempt == 3 )) && fail "stapling failed"
    sleep 15
  done
  xcrun stapler validate "$dmg" | sed 's/^/  /'

  step "Gatekeeper check (as a downloaded file)"
  check="$scratch/gatekeeper"
  rm -rf "$check"; mkdir -p "$check"
  cp "$dmg" "$check/"
  xattr -w com.apple.quarantine "0081;$(printf %x "$(date +%s)");Safari;" "$check/${dmg:t}"
  spctl -a -vvv -t open --context context:primary-signature "$check/${dmg:t}" 2>&1 | sed 's/^/  /'
  spctl -a -t open --context context:primary-signature "$check/${dmg:t}" 2>/dev/null \
    || fail "Gatekeeper rejects the DMG"
  mount=$(hdiutil attach "$check/${dmg:t}" -nobrowse -noautoopen -readonly 2>/dev/null \
    | awk -F '\t' '/\/Volumes\// { print $NF; exit }')
  spctl -a -vvv -t exec "$mount/$name.app" 2>&1 | sed 's/^/  /'
  spctl -a -t exec "$mount/$name.app" 2>/dev/null || { hdiutil detach "$mount" -quiet; fail "Gatekeeper rejects the app"; }
  hdiutil detach "$mount" -quiet
  rm -rf "$check"
fi

# ---------------------------------------------------------------- checksum
step "Checksum"
(cd "$dist" && shasum -a 256 "${dmg:t}" > "${dmg:t}.sha256" && cat "${dmg:t}.sha256" | sed 's/^/  /')

step "Done"
echo "  $dmg"
echo "  $dmg.sha256"
if (( notarize )); then
  cat <<EOF

Next (after you review):
  git tag -a v$version -m "$name $version" && git push origin v$version
  gh release create v$version "$dmg" "$dmg.sha256" --title "$name $version" --notes "…"
EOF
else
  echo "\n  Signed but NOT notarized: do not publish this DMG."
fi
