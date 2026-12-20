"""Prepares the generated iPhone project of «صدى السلفية»: name, sound with the screen off,
Google and Apple sign-in, bundle identifier with the team, and the icon."""
import json, os, pathlib, plistlib, re
from PIL import Image

BID = 'com.abualathari.sada'
ios = pathlib.Path('ios')
p = ios / 'Runner/Info.plist'
d = plistlib.loads(p.read_bytes())
d['CFBundleDisplayName'] = 'صدى السلفية'
d['CFBundleName'] = 'Sada'
d['CFBundleDevelopmentRegion'] = 'ar'
d['CFBundleLocalizations'] = ['ar']
d['ITSAppUsesNonExemptEncryption'] = False
# the lessons go on with the screen off and show on the lock screen
d['UIBackgroundModes'] = sorted(set(d.get('UIBackgroundModes', []) + ['audio'] + (['remote-notification'] if os.environ.get('PUSH') == '1' else [])))
d['LSApplicationQueriesSchemes'] = ['tg', 'https']
# the file chooser (a supervisor picks a recording) mentions these; Apple asks for a sentence for each
d['NSPhotoLibraryUsageDescription'] = 'يُستخدم حين يختار المشرف تسجيلًا من ملفاته ليرفعه.'
d['NSCameraUsageDescription'] = 'لا يستخدم التطبيق الكاميرا.'
d['NSLocationWhenInUseUsageDescription'] = 'لا يستخدم التطبيق موقعك.'
d['NSMicrophoneUsageDescription'] = 'يُستخدم الميكروفون في البث المباشر فقط: حين يبث الشيخ درسه، أو حين يأذن لك بالكلام فتتكلم.'
d['NSAppleMusicUsageDescription'] = 'يُستخدم حين يختار المشرف تسجيلًا صوتيًّا ليرفعه.'
d['UISupportsDocumentBrowser'] = False
d['LSSupportsOpeningDocumentsInPlace'] = False
IOS_CLIENT = '634004699833-cnrlskttc3qgnr5unghfvo1and1jlaij'
d['GIDClientID'] = IOS_CLIENT + '.apps.googleusercontent.com'
d['CFBundleURLTypes'] = [{'CFBundleTypeRole': 'Editor', 'CFBundleURLSchemes': ['com.googleusercontent.apps.' + IOS_CLIENT]}]
p.write_bytes(plistlib.dumps(d))

(ios / 'Runner/Runner.entitlements').write_text('''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>com.apple.developer.applesignin</key><array><string>Default</string></array>
''' + ('<key>aps-environment</key><string>production</string>\n' if os.environ.get('PUSH') == '1' else '') + '''</dict></plist>
''')

pod = ios / 'Podfile'
if pod.exists():
    s = pod.read_text()
    s = re.sub(r"#?\s*platform :ios, '[\d.]+'", "platform :ios, '15.0'", s, count=1)
    pod.write_text(s)
pbx = ios / 'Runner.xcodeproj/project.pbxproj'
s = pbx.read_text()
s = re.sub(r'IPHONEOS_DEPLOYMENT_TARGET = [\d.]+;', 'IPHONEOS_DEPLOYMENT_TARGET = 15.0;', s)
team = os.environ.get('APPLE_TEAM_ID', '')
extra = '\n\t\t\t\tCODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;'
if team:
    extra += '\n\t\t\t\tDEVELOPMENT_TEAM = %s;' % team
prof = os.environ.get('PROFILE_NAME', '')
if team and prof and os.environ.get('SIGN_IN_BUILD') == '1':
    extra += '\n\t\t\t\tCODE_SIGN_STYLE = Manual;\n\t\t\t\t"CODE_SIGN_IDENTITY[sdk=iphoneos*]" = "Apple Distribution";\n\t\t\t\tPROVISIONING_PROFILE_SPECIFIER = "%s";' % prof
s = s.replace('PRODUCT_BUNDLE_IDENTIFIER = %s;' % BID, 'PRODUCT_BUNDLE_IDENTIFIER = %s;%s' % (BID, extra))
s = re.sub(r'TARGETED_DEVICE_FAMILY = "[\d,]+";', 'TARGETED_DEVICE_FAMILY = "1,2";', s)
pbx.write_text(s)
fw = ios / 'Flutter/AppFrameworkInfo.plist'
if fw.exists():
    t = fw.read_text()
    t = re.sub(r'(<key>MinimumOSVersion</key>\s*<string>)[0-9.]+(</string>)', r'\g<1>15.0\2', t)
    fw.write_text(t)

# the icon (the App Store allows no transparency)
big = Image.open('assets/images/icon.png').convert('RGB').resize((1024, 1024), Image.LANCZOS)
ic = ios / 'Runner/Assets.xcassets/AppIcon.appiconset'
for e in json.loads((ic / 'Contents.json').read_text())['images']:
    if 'filename' not in e:
        continue
    px = round(float(e['size'].split('x')[0]) * int(e['scale'][0]))
    big.resize((px, px), Image.LANCZOS).save(ic / e['filename'])
print('ios patched', 'team set' if team else 'no team')
