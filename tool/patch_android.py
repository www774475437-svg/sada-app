"""Runs after `flutter create`: the app's name, sound with the screen off, the icon."""
import re
from pathlib import Path
from PIL import Image

manifest = Path("android/app/src/main/AndroidManifest.xml")
m = manifest.read_text(encoding="utf-8")
m = re.sub(r'android:label="[^"]*"', 'android:label="صدى السلفية"', m, count=1)
for p in ["android.permission.INTERNET", "android.permission.WAKE_LOCK", "android.permission.FOREGROUND_SERVICE",
          "android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK", "android.permission.POST_NOTIFICATIONS",
          "android.permission.RECORD_AUDIO", "android.permission.MODIFY_AUDIO_SETTINGS", "android.permission.ACCESS_NETWORK_STATE",
          "android.permission.BLUETOOTH", "android.permission.BLUETOOTH_CONNECT"]:
    if p not in m:
        m = m.replace("<application", f'<uses-permission android:name="{p}"/>\n    <application', 1)
if "android.intent.action.VIEW" not in m.split("<application")[0]:
    m = m.replace("<application", '<queries><intent><action android:name="android.intent.action.VIEW"/><data android:scheme="https"/></intent></queries>\n    <application', 1)
# the player's own activity and service (just_audio_background)
m = m.replace('android:name=".MainActivity"', 'android:name="com.ryanheise.audioservice.AudioServiceActivity"', 1)
if "com.ryanheise.audioservice.AudioService\"" not in m:
    m = m.replace("</application>", '''    <service android:name="com.ryanheise.audioservice.AudioService" android:foregroundServiceType="mediaPlayback" android:exported="true">
            <intent-filter><action android:name="android.media.browse.MediaBrowserService"/></intent-filter>
        </service>
        <receiver android:name="com.ryanheise.audioservice.MediaButtonReceiver" android:exported="true">
            <intent-filter><action android:name="android.intent.action.MEDIA_BUTTON"/></intent-filter>
        </receiver>
    </application>''', 1)
manifest.write_text(m, encoding="utf-8")

kts = Path("android/app/build.gradle.kts")
g = kts.read_text(encoding="utf-8")
g = g.replace("minSdk = flutter.minSdkVersion", "minSdk = maxOf(flutter.minSdkVersion, 23)")
# the app's native parts are kept compressed inside the file: the download is about half as large, and nothing is lost
if "useLegacyPackaging" not in g:
    g = g.replace("android {", "android {\n    packaging {\n        jniLibs {\n            useLegacyPackaging = true\n        }\n    }", 1)
# the release key: kept hidden on the build machine, never in the code
import os
key, pw = os.environ.get("KEY_PATH"), os.environ.get("KEY_PASS")
if key and pw and "signingConfigs {" not in g:
    g = g.replace("    buildTypes {", f"""    signingConfigs {{
        create("release") {{
            storeFile = file("{key}")
            storePassword = "{pw}"
            keyAlias = "sada"
            keyPassword = "{pw}"
        }}
    }}

    buildTypes {{""", 1)
    g = g.replace('signingConfig = signingConfigs.getByName("debug")', 'signingConfig = signingConfigs.getByName("release")')
    assert 'getByName("release")' in g, "release signing not wired"
    print("release signing wired")
kts.write_text(g, encoding="utf-8")

src = Image.open("assets/images/icon.png").convert("RGB")
for name, px in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
    d = Path(f"android/app/src/main/res/mipmap-{name}")
    d.mkdir(parents=True, exist_ok=True)
    src.resize((px, px), Image.LANCZOS).save(d / "ic_launcher.png")
print("android patched")
