#!/bin/zsh
# Makes the app's release signing key and android/key.properties, and prints the SHA-1 that Google sign-in
# needs. Run it once, by hand: it asks for a password and shows it nowhere.
#
#   tool/make_release_key.sh [folder for the key]        (default: ~/Keys/all-know-note)
#
# ★ The folder has to be backed up. Without this key no update can ever be installed over the app.
set -euo pipefail

APP="${0:A:h:h}"
DIR="${1:-$HOME/Keys/all-know-note}"
KEY="$DIR/all-know-note-release.jks"
PROPS="$APP/android/key.properties"
KEYTOOL="${JAVA_HOME:-/Applications/Android Studio.app/Contents/jbr/Contents/Home}/bin/keytool"

[[ -x "$KEYTOOL" ]] || { echo "找不到 keytool：請先安裝 Android Studio，或設定 JAVA_HOME"; exit 1; }
for f in "$KEY" "$PROPS"; do
  [[ -e "$f" ]] && { echo "已經有 $f，為了不蓋掉現有的金鑰，先停下來"; exit 1; }
done

echo "設定正式簽章的密碼（至少 12 個字，只用英文、數字與一般符號；輸入時畫面不會顯示）"
read -rs "pass?密碼：" || exit 1; echo
read -rs "again?再輸入一次：" || exit 1; echo
[[ "$pass" == "$again" ]] || { echo "兩次輸入的不一樣，請重新執行"; exit 1; }
(( ${#pass} >= 12 )) || { echo "密碼太短，請重新執行"; exit 1; }
[[ "$pass" =~ '^[!-~]+$' ]] || { echo "密碼只能用英文、數字與一般符號，不能有空白，請重新執行"; exit 1; }

umask 077
mkdir -p "$DIR"
# Through the environment: an argument would show in the list of running programs.
export AKN_KEY_PASS="$pass"
"$KEYTOOL" -genkeypair -keystore "$KEY" -storetype PKCS12 -alias all-know-note -keyalg RSA -keysize 4096 \
  -validity 36500 -dname "CN=all-know-note" -storepass:env AKN_KEY_PASS 2>/dev/null \
  || { echo "產生金鑰沒有成功"; exit 1; }

# A backslash starts an escape in a .properties file.
escaped="${pass//\\/\\\\}"
{
  print -r -- "storeFile=$KEY"
  print -r -- "storePassword=$escaped"
  print -r -- "keyAlias=all-know-note"
  print -r -- "keyPassword=$escaped"
} > "$PROPS"

echo
echo "金鑰做好了：$KEY"
echo "這一行是 Google Cloud 要填的："
# In English: the fingerprint's label is looked for below.
"$KEYTOOL" -J-Duser.language=en -list -v -keystore "$KEY" -alias all-know-note -storepass:env AKN_KEY_PASS 2>/dev/null | grep "SHA1:" | sed 's/^[[:space:]]*SHA1: /SHA-1  /'
