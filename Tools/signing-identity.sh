#!/bin/bash
# Creates a signing identity that is only used to sign Bellboy on this Mac.
#
# Why: without one, Bellboy is "ad-hoc" signed and macOS sees every new build as a different app,
# so it drops the Accessibility and camera permissions each time you rebuild. Signed with the same
# certificate every time, Bellboy keeps them.
#
# What it makes: one self-signed certificate ("Bellboy Local Signing") in its own small keychain,
# ~/Library/Keychains/bellboy-signing.keychain-db. Your login keychain isn't touched. The keychain
# has an empty password so builds never ask for one; like any local signing key that doesn't prompt,
# anything running as you could use it to sign as Bellboy. Nobody else trusts this certificate.
#
# To undo: security delete-keychain ~/Library/Keychains/bellboy-signing.keychain-db
set -euo pipefail

NAME="Bellboy Local Signing"
KEYCHAIN="$HOME/Library/Keychains/bellboy-signing.keychain-db"

if [ -f "$KEYCHAIN" ] && security find-identity -p codesigning "$KEYCHAIN" | grep -q "$NAME"; then
    echo "The signing identity already exists."
    exit 0
fi

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

cat > "$WORK/cert.conf" <<CONF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CONF

# macOS's own openssl, so the file format is one `security import` reads.
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$WORK/cert.conf" \
    -keyout "$WORK/key.pem" -out "$WORK/cert.pem" 2>/dev/null
/usr/bin/openssl pkcs12 -export -inkey "$WORK/key.pem" -in "$WORK/cert.pem" -name "$NAME" \
    -out "$WORK/identity.p12" -passout pass:transport

[ -f "$KEYCHAIN" ] || security create-keychain -p "" "$KEYCHAIN"
chmod 600 "$KEYCHAIN"                                 # only you can read the file
security set-keychain-settings "$KEYCHAIN"            # never lock on a timer
security unlock-keychain -p "" "$KEYCHAIN"
security import "$WORK/identity.p12" -k "$KEYCHAIN" -P transport -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "" "$KEYCHAIN" >/dev/null

echo "Created \"$NAME\" in $KEYCHAIN"
