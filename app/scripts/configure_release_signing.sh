#!/usr/bin/env bash
set -euo pipefail

: "${ANDROID_KEYSTORE_BASE64:?Missing ANDROID_KEYSTORE_BASE64 GitHub secret}"
: "${ANDROID_KEYSTORE_PASSWORD:?Missing ANDROID_KEYSTORE_PASSWORD GitHub secret}"
: "${ANDROID_KEY_ALIAS:?Missing ANDROID_KEY_ALIAS GitHub secret}"
: "${ANDROID_KEY_PASSWORD:?Missing ANDROID_KEY_PASSWORD GitHub secret}"

cd "$(dirname "$0")/../android/app"
printf '%s' "$ANDROID_KEYSTORE_BASE64" | base64 --decode > upload-keystore.jks
test -s upload-keystore.jks

cat > ../key.properties <<EOF
storePassword=$ANDROID_KEYSTORE_PASSWORD
keyPassword=$ANDROID_KEY_PASSWORD
keyAlias=$ANDROID_KEY_ALIAS
storeFile=upload-keystore.jks
EOF

gradle_file="build.gradle.kts"
test -f "$gradle_file"

python3 - "$gradle_file" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
text = path.read_text(encoding="utf-8")
if "keystoreProperties" in text and 'create("release")' in text:
    raise SystemExit(0)

imports = "import java.util.Properties\nimport java.io.FileInputStream\n"
if "import java.util.Properties" not in text:
    text = imports + text

loader = '''
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

'''
if "val keystoreProperties = Properties()" not in text:
    marker = "android {"
    if marker not in text:
        raise SystemExit("Could not find android { in Gradle Kotlin file")
    text = text.replace(marker, loader + marker, 1)

signing = '''
    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties["keyAlias"] as String
            keyPassword = keystoreProperties["keyPassword"] as String
            storeFile = file(keystoreProperties["storeFile"] as String)
            storePassword = keystoreProperties["storePassword"] as String
        }
    }

'''
if "create(\"release\")" not in text:
    marker = "    buildTypes {"
    if marker not in text:
        raise SystemExit("Could not find buildTypes block in Gradle Kotlin file")
    text = text.replace(marker, signing + marker, 1)

text = text.replace(
    'signingConfig = signingConfigs.getByName("debug")',
    'signingConfig = signingConfigs.getByName("release")'
)
if 'signingConfig = signingConfigs.getByName("release")' not in text:
    # Flutter template can omit explicit signingConfig; add it to release build type.
    marker = '        getByName("release") {'
    if marker in text:
        text = text.replace(marker, marker + '\n            signingConfig = signingConfigs.getByName("release")', 1)
    else:
        marker = '        release {'
        if marker not in text:
            raise SystemExit("Could not locate release build type")
        text = text.replace(marker, marker + '\n            signingConfig = signingConfigs.getByName("release")', 1)

path.write_text(text, encoding="utf-8")
PY

echo "Release signing configured. Keystore and key.properties remain local to the CI runner."
