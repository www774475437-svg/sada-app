"""Runs after `flutter create`: the app's name, sound with the screen off, the icon."""
import re
from pathlib import Path
from PIL import Image

manifest = Path("android/app/src/main/AndroidManifest.xml")
m = manifest.read_text(encoding="utf-8")
m = re.sub(r'android:label="[^"]*"', 'android:label="صدى السلفية"', m, count=1)
for p in ["android.permission.INTERNET", "android.permission.WAKE_LOCK", "android.permission.FOREGROUND_SERVICE",
          "android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK", "android.permission.POST_NOTIFICATIONS"]:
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
kts.write_text(g, encoding="utf-8")

src = Image.open("assets/images/icon.png").convert("RGB")
for name, px in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
    d = Path(f"android/app/src/main/res/mipmap-{name}")
    d.mkdir(parents=True, exist_ok=True)
    src.resize((px, px), Image.LANCZOS).save(d / "ic_launcher.png")
print("android patched")
