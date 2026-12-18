"""«صدى السلفية» on Google Play: the store page (texts, icon, pictures) and the bundle on a track.
Signs in keyless with the workflow's Google credentials (the play-upload service account)."""
import glob, os, sys
import google.auth
from google.auth.transport.requests import AuthorizedSession

PKG = 'com.abualathari.sada'
cred, _ = google.auth.default(scopes=['https://www.googleapis.com/auth/androidpublisher'])
s = AuthorizedSession(cred)
A = f'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{PKG}'
U = f'https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications/{PKG}'
SH = os.environ.get('SHOTS', 'shots') + '/play/'


def ok(r, what, fatal=True):
    if r.status_code >= 300:
        print('FAILED', what, r.status_code, r.url.split('?')[0][-90:], r.text[:1500] if 'html' not in r.text[:30].lower() else '')
        if fatal:
            sys.exit(1)
        return None
    print('done:', what)
    return r.json() if r.text else {}


def rd(n):
    return open('store/' + n, encoding='utf-8').read().strip()


edit = ok(s.post(f'{A}/edits'), 'open edit')['id']
E = f'{A}/edits/{edit}'
print('tracks now:', [(t['track'], [(x.get('versionCodes'), x.get('status')) for x in t.get('releases', [])]) for t in (ok(s.get(f'{E}/tracks'), 'read tracks', False) or {}).get('tracks', [])])

if os.environ.get('LISTING', 'yes') != 'no':
    ok(s.put(f'{E}/listings/ar', json={'language': 'ar', 'title': rd('play_title.txt'), 'shortDescription': rd('play_short.txt'), 'fullDescription': rd('description.txt')}), 'listing ar')
    for kind, files in (('icon', [SH + 'icon512.png']), ('featureGraphic', [SH + 'feature.png']),
                        ('phoneScreenshots', sorted(glob.glob(SH + '0*.png'))[:8]),
                        ('sevenInchScreenshots', sorted(glob.glob(SH + 'tab_*.png'))[:8]),
                        ('tenInchScreenshots', sorted(glob.glob(SH + 'tab_*.png'))[:8])):
        files = [f for f in files if os.path.exists(f)]
        if not files:
            continue
        s.delete(f'{E}/listings/ar/{kind}')
        for f in files:
            ok(s.post(f'{U}/edits/{edit}/listings/ar/{kind}?uploadType=media', data=open(f, 'rb').read(), headers={'Content-Type': 'image/png'}), f'{kind} {os.path.basename(f)}', False)

track = os.environ.get('TRACK', 'alpha')
# the same testers' group the developer's other apps use
if os.environ.get('TESTERS_FROM'):
    o = f"https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{os.environ['TESTERS_FROM']}"
    oe = (ok(s.post(f'{o}/edits'), 'open the other app', False) or {}).get('id')
    if oe:
        t = ok(s.get(f'{o}/edits/{oe}/testers/{track}'), 'read its testers', False) or {}
        s.delete(f'{o}/edits/{oe}')
        if t.get('googleGroups'):
            print('testers groups:', len(t['googleGroups']))
            ok(s.put(f'{E}/testers/{track}', json={'googleGroups': t['googleGroups']}), 'testers set', False)

aab = os.environ.get('AAB')
if aab and os.path.exists(aab):
    size = os.path.getsize(aab)
    st = s.post(f'{U}/edits/{edit}/bundles?uploadType=resumable', headers={'X-Upload-Content-Type': 'application/octet-stream', 'X-Upload-Content-Length': str(size)})
    if st.status_code >= 300:
        print('FAILED start upload', st.status_code, st.text[:1500])
        sys.exit(1)
    with open(aab, 'rb') as f:
        r = s.put(st.headers['Location'], data=f, headers={'Content-Type': 'application/octet-stream', 'Content-Length': str(size)}, timeout=3600)
    vc = ok(r, 'upload bundle')['versionCode']
    for status in (os.environ.get('STATUS', 'completed'), 'draft'):
        r = s.put(f'{E}/tracks/{track}', json={'track': track, 'releases': [{'versionCodes': [str(vc)], 'status': status,
                  'releaseNotes': [{'language': 'ar', 'text': rd('play_notes.txt')}]}]})
        if ok(r, f'release {vc} on {track} as {status}', False) is not None:
            break
r = s.post(f'{E}:commit')
if r.status_code >= 300 and 'changesNotSentForReview' in r.text:
    r = s.post(f'{E}:commit?changesNotSentForReview=true')
ok(r, 'commit', False)
print('ALL DONE')
