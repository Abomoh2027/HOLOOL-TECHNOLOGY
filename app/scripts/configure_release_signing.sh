#!/usr/bin/env bash
set -euo pipefail

gradle_file="android/app/build.gradle.kts"
key_file="android/key.properties"

if [[ ! -s "$gradle_file" ]]; then
  echo "Android Gradle Kotlin build file was not generated: $gradle_file" >&2
  exit 1
fi

if [[ ! -s "$key_file" ]]; then
  echo "A release signing key.properties file is required." >&2
  exit 1
fi

python3 - "$gradle_file" <<'PY'
from pathlib import Path
import re
import sys

path = Path(sys.argv[1])
text = path.read_text(encoding="utf-8")

properties = """val keystoreProperties = java.util.Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (!keystorePropertiesFile.exists()) {
    throw GradleException("Release signing properties are missing.")
}
keystoreProperties.load(java.io.FileInputStream(keystorePropertiesFile))

"""

if "val keystoreProperties = java.util.Properties()" not in text:
    match = re.search(r"(?m)^android\\s*\\{", text)
    if not match:
        raise SystemExit("Could not locate the android { } block.")
    text = text[:match.start()] + properties + text[match.start():]

signing = """    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties.getProperty("keyAlias")
            keyPassword = keystoreProperties.getProperty("keyPassword")
            storeFile = rootProject.file(keystoreProperties.getProperty("storeFile"))
            storePassword = keystoreProperties.getProperty("storePassword")
        }
    }

"""

if 'create("release")' not in text:
    match = re.search(r"(?m)^\\s*buildTypes\\s*\\{", text)
    if not match:
        raise SystemExit("Could not locate buildTypes { } in the Android app Gradle file.")
    text = text[:match.start()] + signing + text[match.start():]

debug_signing = 'signingConfig = signingConfigs.getByName("debug")'
if debug_signing in text:
    text = text.replace(debug_signing, 'signingConfig = signingConfigs.getByName("release")', 1)
elif 'signingConfig = signingConfigs.getByName("release")' not in text:
    # Insert a release build type if the template did not generate one.
    match = re.search(r"(?m)^\\s*buildTypes\\s*\\{", text)
    if not match:
        raise SystemExit("Could not configure release signing because buildTypes is missing.")
    start = match.end()
    text = text[:start] + '\\n        getByName("release") {\\n            signingConfig = signingConfigs.getByName("release")\\n        }\\n' + text[start:]

path.write_text(text, encoding="utf-8")
PY

echo "Release signing configuration applied without writing any secrets to source control."
