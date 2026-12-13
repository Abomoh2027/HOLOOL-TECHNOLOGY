#!/usr/bin/env bash
set -euo pipefail

if ! command -v flutter >/dev/null 2>&1; then
  echo "Flutter SDK is required. Install Flutter stable and retry." >&2
  exit 127
fi

flutter create --platforms=android --org com.holool --project-name holool_app .

# Flutter creates a placeholder widget test for a new project; keep only maintained tests.
rm -f test/widget_test.dart

manifest="android/app/src/main/AndroidManifest.xml"
if [[ -f "$manifest" ]]; then
  python3 - "$manifest" <<'PY'
from pathlib import Path
import re
import sys

manifest = Path(sys.argv[1])
content = manifest.read_text(encoding="utf-8")
content = content.replace('android:label="holool_app"', 'android:label="حُلول للتقنية"')

# Network access must be declared in the main manifest for release builds too.
if "android.permission.INTERNET" not in content:
    content, count = re.subn(
        r'(?m)^(\s*)<application\b',
        r'    <uses-permission android:name="android.permission.INTERNET" />\n\1<application',
        content,
        count=1,
    )
    if count != 1:
        raise SystemExit("Could not locate the Android application element to add INTERNET permission.")

manifest.write_text(content, encoding="utf-8")
PY
fi

echo "Android platform scaffold generated. Review signing configuration before release builds."
