from pathlib import Path
import re

manifest = Path("android/app/src/main/AndroidManifest.xml")
text = manifest.read_text()
permissions = [
    "android.permission.INTERNET",
    "android.permission.RECORD_AUDIO",
]
for permission in permissions:
    tag = f'<uses-permission android:name="{permission}"/>'
    if permission not in text:
        text = text.replace("<manifest", "<manifest", 1)
        pos = text.find(">")
        text = text[:pos+1] + "\n    " + tag + text[pos+1:]
manifest.write_text(text)

gradle = Path("android/app/build.gradle")
if gradle.exists():
    s = gradle.read_text()
    if "minSdkVersion" in s:
        s = re.sub(r"minSdkVersion\s+\d+", "minSdkVersion 23", s)
    gradle.write_text(s)
elif Path("android/app/build.gradle.kts").exists():
    gradle = Path("android/app/build.gradle.kts")
    s = gradle.read_text()
    s = re.sub(r"minSdk\s*=\s*\d+", "minSdk = 23", s)
    gradle.write_text(s)
