"""The App Store page of «صدى السلفية» through the App Store Connect API: what is there (DO=look),
filling what is missing (DO=prepare), and sending it to Apple's review (DO=submit)."""
import hashlib, json, os, sys, time, urllib.request, urllib.error
import jwt

e = os.environ
tok = jwt.encode({'iss': e['ASC_ISSUER_ID'], 'iat': int(time.time()), 'exp': int(time.time()) + 1100, 'aud': 'appstoreconnect-v1'},
                 e['ASC_KEY_P8'], algorithm='ES256', headers={'kid': e['ASC_KEY_ID']})
D = e.get('STORE_DIR', 'store/')


def api(method, path, body=None):
    req = urllib.request.Request('https://api.appstoreconnect.apple.com' + path, method=method,
                                 data=json.dumps(body).encode() if body else None,
                                 headers={'Authorization': 'Bearer ' + tok, 'Content-Type': 'application/json'})
    try:
        r = urllib.request.urlopen(req, timeout=60).read()
        return json.loads(r) if r else {}
    except urllib.error.HTTPError as x:
        msg = x.read().decode()[:3000]
        print('HTTP', x.code, method, path.split('?')[0], msg)
        return {'error': x.code, 'msg': msg}


def ok(r, what):
    good = 'error' not in r
    print(('done: ' if good else 'FAILED: ') + what)
    return good


def rd(name):
    return open(D + name, encoding='utf-8').read().strip()


def pages(path):
    out = []
    while path:
        r = api('GET', path)
        out += r.get('data', [])
        path = (r.get('links', {}).get('next') or '').replace('https://api.appstoreconnect.apple.com', '') or None
    return out


app = api('GET', '/v1/apps?filter[bundleId]=com.abualathari.sada')['data'][0]
aid = app['id']
print('app:', app['attributes']['name'], aid, app['attributes'].get('primaryLocale'))
vs = api('GET', f'/v1/apps/{aid}/appStoreVersions?limit=5')['data']
for v in vs:
    a = v['attributes']
    b = api('GET', f"/v1/appStoreVersions/{v['id']}/build").get('data')
    print('version', a['versionString'], a.get('appStoreState'), '| copyright', a.get('copyright'), '| build', b and b['attributes']['version'])
    for l in api('GET', f"/v1/appStoreVersions/{v['id']}/appStoreVersionLocalizations").get('data', []):
        la = l['attributes']
        print('  page', la['locale'], {k: len(la.get(k) or '') for k in ('description', 'keywords', 'promotionalText')}, la.get('supportUrl'))
        for s in api('GET', f"/v1/appStoreVersionLocalizations/{l['id']}/appScreenshotSets?include=appScreenshots").get('data', []):
            print('    screenshots', s['attributes']['screenshotDisplayType'], len((s.get('relationships', {}).get('appScreenshots', {}).get('data')) or []))
        for ps in api('GET', f"/v1/appStoreVersionLocalizations/{l['id']}/appPreviewSets").get('data', []):
            for pv in api('GET', f"/v1/appPreviewSets/{ps['id']}/appPreviews").get('data', []):
                pa = pv['attributes']
                print('    film', ps['attributes']['previewType'], pa.get('fileName'), (pa.get('assetDeliveryState') or {}).get('state'), (pa.get('assetDeliveryState') or {}).get('errors'), bool(pa.get('videoUrl')))
builds = api('GET', f'/v1/builds?filter[app]={aid}&sort=-uploadedDate&limit=5').get('data', [])
for b in builds:
    print('build', b['attributes']['version'], b['attributes']['processingState'])
DO = e.get('DO', 'look')
if DO == 'cancel':
    for rs in api('GET', f'/v1/apps/{aid}/reviewSubmissions?filter[state]=WAITING_FOR_REVIEW,READY_FOR_REVIEW&limit=5').get('data', []):
        r = api('PATCH', f"/v1/reviewSubmissions/{rs['id']}", {'data': {'type': 'reviewSubmissions', 'id': rs['id'], 'attributes': {'canceled': True}}})
        print('CANCELED review submission:', r.get('data', {}).get('attributes', {}).get('state') if 'data' in r else 'FAILED')
    sys.exit(0)
if DO not in ('prepare', 'submit'):
    sys.exit(0)

print('================ prepare')
ts = [t['id'] for t in pages('/v1/territories?limit=200')]
ts_no_china = [t for t in ts if t != 'CHN']

if 'data' not in api('GET', f'/v1/apps/{aid}/appAvailabilityV2'):
    ok(api('POST', '/v2/appAvailabilities', {
        'data': {'type': 'appAvailabilities', 'attributes': {'availableInNewTerritories': True},
                 'relationships': {'app': {'data': {'type': 'apps', 'id': aid}},
                                   'territoryAvailabilities': {'data': [{'type': 'territoryAvailabilities', 'id': '${t%s}' % t} for t in ts]}}},
        'included': [{'type': 'territoryAvailabilities', 'id': '${t%s}' % t, 'attributes': {'available': t != 'CHN'},
                      'relationships': {'territory': {'data': {'type': 'territories', 'id': t}}}} for t in ts]}), 'availability in %d countries (China mainland needs its own filings)' % len(ts_no_china))
else:
    print('availability already set')
if not api('GET', f'/v1/appPriceSchedules/{aid}/manualPrices?limit=5').get('data'):
    pts = api('GET', f'/v1/apps/{aid}/appPricePoints?filter[territory]=USA&limit=200').get('data', [])
    free = next((x['id'] for x in pts if float(x['attributes']['customerPrice']) == 0.0), None)
    ok(api('POST', '/v1/appPriceSchedules', {
        'data': {'type': 'appPriceSchedules', 'relationships': {
            'app': {'data': {'type': 'apps', 'id': aid}}, 'baseTerritory': {'data': {'type': 'territories', 'id': 'USA'}},
            'manualPrices': {'data': [{'type': 'appPrices', 'id': '${p0}'}]}}},
        'included': [{'type': 'appPrices', 'id': '${p0}', 'attributes': {'startDate': None},
                      'relationships': {'appPricePoint': {'data': {'type': 'appPricePoints', 'id': free}}}}]}), 'price: free')
else:
    print('price already set')

ver = next((v for v in vs if (v['attributes'].get('appStoreState') or '') in
            ('PREPARE_FOR_SUBMISSION', 'REJECTED', 'METADATA_REJECTED', 'DEVELOPER_REJECTED', 'INVALID_BINARY')), None)
if ver is None:
    print('FAILED: no version open for changes')
    sys.exit(0)
vid = ver['id']
ok(api('PATCH', f'/v1/appStoreVersions/{vid}', {'data': {'type': 'appStoreVersions', 'id': vid,
   'attributes': {'copyright': '2026 أبو عبد الرحمن الأثري', 'releaseType': 'AFTER_APPROVAL'}}}), 'copyright, release after approval')

want = int(e.get('MIN_BUILD') or 0)
bs = [b for b in builds if b['attributes']['processingState'] == 'VALID' and not b['attributes'].get('expired') and int(b['attributes']['version']) >= want]
build_ok = bool(bs) and ok(api('PATCH', f'/v1/appStoreVersions/{vid}/relationships/build', {'data': {'type': 'builds', 'id': bs[0]['id']}}),
                           'build %s attached' % (bs[0]['attributes']['version'] if bs else ''))
if not bs:
    print('FAILED: no ready build numbered %d or later yet' % want)

for l in api('GET', f'/v1/appStoreVersions/{vid}/appStoreVersionLocalizations').get('data', []):
    ok(api('PATCH', f"/v1/appStoreVersionLocalizations/{l['id']}", {'data': {'type': 'appStoreVersionLocalizations', 'id': l['id'], 'attributes': {
        'description': rd('description.txt'), 'keywords': rd('keywords.txt'), 'promotionalText': rd('promo.txt'),
        'supportUrl': 'https://t.me/alhsaar4', 'marketingUrl': 'https://sada-bot.www774475437.workers.dev/app/get'}}}), 'page texts ' + l['attributes']['locale'])

# the pictures from the store-art branch: 6.9-inch phone and 13-inch iPad
import glob


def put_shots(kind, files):
    for l in api('GET', f'/v1/appStoreVersions/{vid}/appStoreVersionLocalizations').get('data', []):
        sets = api('GET', f"/v1/appStoreVersionLocalizations/{l['id']}/appScreenshotSets").get('data', [])
        st = next((x for x in sets if x['attributes']['screenshotDisplayType'] == kind), None)
        have = len(api('GET', f"/v1/appScreenshotSets/{st['id']}/appScreenshots").get('data', [])) if st else 0
        if have >= len(files) or not files:
            print(kind, 'pictures already there:', have)
            continue
        if st is None:
            st = api('POST', '/v1/appScreenshotSets', {'data': {'type': 'appScreenshotSets', 'attributes': {'screenshotDisplayType': kind},
                     'relationships': {'appStoreVersionLocalization': {'data': {'type': 'appStoreVersionLocalizations', 'id': l['id']}}}}}).get('data')
        else:
            for sh in api('GET', f"/v1/appScreenshotSets/{st['id']}/appScreenshots").get('data', []):
                api('DELETE', f"/v1/appScreenshots/{sh['id']}")
        up = 0
        for f in files:
            blob = open(f, 'rb').read()
            r = api('POST', '/v1/appScreenshots', {'data': {'type': 'appScreenshots', 'attributes': {'fileName': os.path.basename(f), 'fileSize': len(blob)},
                    'relationships': {'appScreenshotSet': {'data': {'type': 'appScreenshotSets', 'id': st['id']}}}}}).get('data')
            if not r:
                continue
            for op in r['attributes']['uploadOperations']:
                q = urllib.request.Request(op['url'], method=op['method'], data=blob[op['offset']:op['offset'] + op['length']],
                                           headers={h['name']: h['value'] for h in op['requestHeaders']})
                urllib.request.urlopen(q, timeout=180).read()
            up += 'error' not in api('PATCH', f"/v1/appScreenshots/{r['id']}", {'data': {'type': 'appScreenshots', 'id': r['id'],
                                     'attributes': {'uploaded': True, 'sourceFileChecksum': hashlib.md5(blob).hexdigest()}}})
        print('done: %s pictures %d of %d' % (kind, up, len(files)))


put_shots('APP_IPHONE_67', sorted(glob.glob(e.get('SHOTS', 'shots') + '/phone_*.png')))
put_shots('APP_IPAD_PRO_3GEN_129', sorted(glob.glob(e.get('SHOTS', 'shots') + '/ipad_*.png')))

# the short film of the app (15–30 seconds) for the 6.9-inch display
if os.path.exists(D + 'preview.mp4'):
    film = open(D + 'preview.mp4', 'rb').read()
    for l in api('GET', f'/v1/appStoreVersions/{vid}/appStoreVersionLocalizations').get('data', []):
        sets = api('GET', f"/v1/appStoreVersionLocalizations/{l['id']}/appPreviewSets").get('data', [])
        ps = next((x for x in sets if x['attributes']['previewType'] == 'IPHONE_67'), None)
        if ps and api('GET', f"/v1/appPreviewSets/{ps['id']}/appPreviews").get('data'):
            print('film already there')
            continue
        if ps is None:
            ps = api('POST', '/v1/appPreviewSets', {'data': {'type': 'appPreviewSets', 'attributes': {'previewType': 'IPHONE_67'},
                     'relationships': {'appStoreVersionLocalization': {'data': {'type': 'appStoreVersionLocalizations', 'id': l['id']}}}}}).get('data')
        if not ps:
            continue
        r = api('POST', '/v1/appPreviews', {'data': {'type': 'appPreviews', 'attributes': {'fileName': 'preview.mp4', 'fileSize': len(film), 'mimeType': 'video/mp4'},
                'relationships': {'appPreviewSet': {'data': {'type': 'appPreviewSets', 'id': ps['id']}}}}}).get('data')
        if not r:
            continue
        for op in r['attributes']['uploadOperations']:
            q = urllib.request.Request(op['url'], method=op['method'], data=film[op['offset']:op['offset'] + op['length']],
                                       headers={h['name']: h['value'] for h in op['requestHeaders']})
            urllib.request.urlopen(q, timeout=300).read()
        ok(api('PATCH', f"/v1/appPreviews/{r['id']}", {'data': {'type': 'appPreviews', 'id': r['id'],
           'attributes': {'uploaded': True, 'sourceFileChecksum': hashlib.md5(film).hexdigest(), 'previewFrameTimeCode': '00:00:09:00'}}}), 'film uploaded')


# the app's own details: subtitle and privacy page, category, age, content rights
info = next((i for i in api('GET', f'/v1/apps/{aid}/appInfos').get('data', []) if i['attributes'].get('appStoreState') != 'READY_FOR_SALE'), None)
if info:
    for il in api('GET', f"/v1/appInfos/{info['id']}/appInfoLocalizations").get('data', []):
        ok(api('PATCH', f"/v1/appInfoLocalizations/{il['id']}", {'data': {'type': 'appInfoLocalizations', 'id': il['id'], 'attributes': {
            'subtitle': rd('subtitle.txt'), 'privacyPolicyUrl': 'https://sada-bot.www774475437.workers.dev/app/privacy'}}}), 'subtitle and privacy page ' + il['attributes']['locale'])
    ok(api('PATCH', f"/v1/appInfos/{info['id']}", {'data': {'type': 'appInfos', 'id': info['id'], 'relationships': {
        'primaryCategory': {'data': {'type': 'appCategories', 'id': 'EDUCATION'}},
        'secondaryCategory': {'data': {'type': 'appCategories', 'id': 'REFERENCE'}}}}}), 'category: Education, Reference')
    ar = api('GET', f"/v1/appInfos/{info['id']}/ageRatingDeclaration").get('data')
    if ar:
        none = 'NONE'
        attrs = {k: none for k in ('alcoholTobaccoOrDrugUseOrReferences', 'contests', 'gamblingSimulated', 'medicalOrTreatmentInformation',
                                   'profanityOrCrudeHumor', 'sexualContentGraphicAndNudity', 'sexualContentOrNudity', 'horrorOrFearThemes',
                                   'matureOrSuggestiveThemes', 'violenceCartoonOrFantasy', 'violenceRealistic', 'violenceRealisticProlongedGraphicOrSadistic',
                                   'gunsOrOtherWeapons')}
        attrs.update({'gambling': False, 'unrestrictedWebAccess': False, 'messagingAndChat': True, 'userGeneratedContent': True,
                      'advertising': False, 'lootBox': False, 'socialMedia': True, 'healthOrWellnessTopics': False, 'parentalControls': False, 'ageAssurance': False})
        r = api('PATCH', f"/v1/ageRatingDeclarations/{ar['id']}", {'data': {'type': 'ageRatingDeclarations', 'id': ar['id'], 'attributes': attrs}})
        if 'error' in r:
            # an older set of questions: send only those the server knows
            known = set(ar['attributes'].keys())
            r = api('PATCH', f"/v1/ageRatingDeclarations/{ar['id']}", {'data': {'type': 'ageRatingDeclarations', 'id': ar['id'],
                    'attributes': {k: v for k, v in attrs.items() if k in known}}})
        ok(r, 'age rating answers')
ok(api('PATCH', f'/v1/apps/{aid}', {'data': {'type': 'apps', 'id': aid, 'attributes': {'contentRightsDeclaration': 'USES_THIRD_PARTY_CONTENT'}}}), 'content rights: the foundation\'s own recordings, with its permission')
# Apple's reviewer: the developer's contact as given for his other apps on this account
contact = {k: None for k in ('contactFirstName', 'contactLastName', 'contactPhone', 'contactEmail')}
for other in api('GET', '/v1/apps?limit=50').get('data', []):
    if other['id'] == aid or all(contact.values()):
        continue
    for ov in api('GET', f"/v1/apps/{other['id']}/appStoreVersions?limit=3").get('data', []):
        od = (api('GET', f"/v1/appStoreVersions/{ov['id']}/appStoreReviewDetail").get('data') or {}).get('attributes', {})
        for k in contact:
            contact[k] = contact[k] or od.get(k)
if e.get('PHONE'):
    contact['contactPhone'] = e['PHONE']
print('contact known:', {k: bool(v) for k, v in contact.items()})
attrs = dict({k: v for k, v in contact.items() if v}, demoAccountRequired=False, notes=rd('review_notes.txt'))
rdv = api('GET', f'/v1/appStoreVersions/{vid}/appStoreReviewDetail').get('data')
if rdv:
    ok(api('PATCH', f"/v1/appStoreReviewDetails/{rdv['id']}", {'data': {'type': 'appStoreReviewDetails', 'id': rdv['id'], 'attributes': attrs}}), 'review contact and notes')
else:
    ok(api('POST', '/v1/appStoreReviewDetails', {'data': {'type': 'appStoreReviewDetails', 'attributes': attrs,
       'relationships': {'appStoreVersion': {'data': {'type': 'appStoreVersions', 'id': vid}}}}}), 'review contact and notes')

if DO != 'submit':
    sys.exit(0)
print('================ submit')
if not build_ok:
    print('FAILED: not sent, the build is not attached')
    sys.exit(0)
rs = api('GET', f'/v1/apps/{aid}/reviewSubmissions?filter[state]=READY_FOR_REVIEW,UNRESOLVED_ISSUES&limit=5').get('data', [])
sub = rs[0] if rs else api('POST', '/v1/reviewSubmissions', {'data': {'type': 'reviewSubmissions', 'attributes': {'platform': 'IOS'},
                           'relationships': {'app': {'data': {'type': 'apps', 'id': aid}}}}}).get('data')
if not sub:
    print('FAILED: the review request could not be opened')
    sys.exit(0)
if not api('GET', f"/v1/reviewSubmissions/{sub['id']}/items").get('data'):
    if not ok(api('POST', '/v1/reviewSubmissionItems', {'data': {'type': 'reviewSubmissionItems', 'relationships': {
            'reviewSubmission': {'data': {'type': 'reviewSubmissions', 'id': sub['id']}},
            'appStoreVersion': {'data': {'type': 'appStoreVersions', 'id': vid}}}}}), 'version added to the review request'):
        sys.exit(0)
r = api('PATCH', f"/v1/reviewSubmissions/{sub['id']}", {'data': {'type': 'reviewSubmissions', 'id': sub['id'], 'attributes': {'submitted': True}}})
print('SENT TO APPLE REVIEW:', r['data']['attributes'].get('state') if 'data' in r else 'FAILED')
