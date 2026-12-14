#!/bin/zsh
# Makes the app's release signing key, once: android/all-know-note-release.jks and android/key.properties, with a
# random password that only the second file holds. Both stay out of git. Every release build after that reads
# them by itself. Prints the SHA-1 that Google sign-in needs.
#
# ★ Back both files up. Without this key no update can ever be installed over the app.
set -euo pipefail

ANDROID="${0:A:h:h}/android"
KEY="$ANDROID/all-know-note-release.jks"
PROPS="$ANDROID/key.properties"
KEYTOOL="${JAVA_HOME:-/Applications/Android Studio.app/Contents/jbr/Contents/Home}/bin/keytool"

[[ -x "$KEYTOOL" ]] || { echo "keytool not found: install Android Studio or set JAVA_HOME"; exit 1; }
for f in "$KEY" "$PROPS"; do
  [[ -e "$f" ]] && { echo "$f exists already; stopping so as not to replace the key"; exit 1; }
done

umask 077
# Through the environment: an argument would show in the list of running programs.
export AKN_KEY_PASS="$(openssl rand -hex 24)"
"$KEYTOOL" -genkeypair -keystore "$KEY" -storetype PKCS12 -alias all-know-note -keyalg RSA -keysize 4096 \
  -validity 36500 -dname "CN=all-know-note" -storepass:env AKN_KEY_PASS 2>/dev/null

cat > "$PROPS" <<EOF
storeFile=all-know-note-release.jks
storePassword=$AKN_KEY_PASS
keyAlias=all-know-note
keyPassword=$AKN_KEY_PASS
EOF

# In English: the fingerprint's label is looked for.
"$KEYTOOL" -J-Duser.language=en -list -v -keystore "$KEY" -alias all-know-note -storepass:env AKN_KEY_PASS 2>/dev/null \
  | grep "SHA1:" | sed 's/^[[:space:]]*SHA1: /SHA-1  /'
