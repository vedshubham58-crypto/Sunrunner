#!/bin/bash
# Signs a Sunrunner .aab with the Google Play upload key (signing/upload-key.p12.enc).
# Usage: SIGNING_PASSWORD=... tools/sign_aab.sh in.aab out.aab
set -euo pipefail
in=$1; out=$2
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
openssl enc -d -aes-256-cbc -pbkdf2 -iter 600000 -in "$(dirname "$0")/../signing/upload-key.p12.enc" \
  -out "$tmp/upload.p12" -pass env:SIGNING_PASSWORD
cp "$in" "$tmp/b.aab"
# drop the debug signature, then sign with the upload key
zip -q -d "$tmp/b.aab" 'META-INF/*.SF' 'META-INF/*.RSA' 'META-INF/MANIFEST.MF' 2>/dev/null || true
jarsigner -J-Duser.language=en -keystore "$tmp/upload.p12" -storetype PKCS12 -storepass:env SIGNING_PASSWORD \
  -sigalg SHA256withRSA -digestalg SHA-256 "$tmp/b.aab" upload >/dev/null
jarsigner -verify "$tmp/b.aab" | grep -q "jar verified" && echo "signed and verified"
cp "$tmp/b.aab" "$out"
