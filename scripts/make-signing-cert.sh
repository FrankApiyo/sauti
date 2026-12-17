#!/bin/zsh
# Creates a self-signed code-signing identity in the login keychain. Signing every build
# with the same identity keeps macOS permission grants (Accessibility, Microphone)
# across rebuilds; ad-hoc signatures change with every build and lose them.
set -euo pipefail
NAME="Sauti Local Signing"
IDENTITIES=$(security find-identity -p codesigning)
if [[ "$IDENTITIES" == *"\"$NAME\""* ]]; then
  echo "Already present: $NAME"; exit 0
fi
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
trap 'rm -rf "$WORK"; exit 130' INT TERM HUP
PASS=$(head -c 18 /dev/urandom | base64)
if ! /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -subj "/CN=$NAME" \
  -keyout "$WORK/key.pem" -out "$WORK/cert.pem" \
  -addext "keyUsage=critical,digitalSignature" \
  -addext "extendedKeyUsage=critical,codeSigning" \
  -addext "basicConstraints=critical,CA:false" 2>"$WORK/req.log"; then
  cat "$WORK/req.log" >&2
  echo "Could not create the signing key and certificate." >&2
  exit 1
fi
/usr/bin/openssl pkcs12 -export -inkey "$WORK/key.pem" -in "$WORK/cert.pem" -name "$NAME" \
  -out "$WORK/id.p12" -passout "pass:$PASS" -keypbe PBE-SHA1-3DES -certpbe PBE-SHA1-3DES -macalg sha1
# -T lets codesign use the key without a prompt once you choose Always Allow. Any program running
# as you can then sign with it, and so swap in its own binary that keeps Sauti's permissions.
# To be asked on every signing instead, drop -T and answer Allow, not Always Allow.
# -x makes the private key non-extractable, so the keychain refuses to export it.
security import "$WORK/id.p12" -k "$HOME/Library/Keychains/login.keychain-db" -P "$PASS" -x \
  -T /usr/bin/codesign
echo "Created $NAME. The first signing may ask for your login password: choose Always Allow."
