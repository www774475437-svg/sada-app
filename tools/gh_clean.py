# -*- coding: utf-8 -*-
"""حذف الإصدارات القديمة من GitHub: يبقى آخر 5 نسخ من كل تطبيق،
ويُحذف تفسير الحجوري (hajuri-tafsir-*) من smart-mushaf-store.
لا يلمس المخازن ولا الإصدارات الخاصة (windows, play-aab, demo, المصحف المرتل، نماذج التسميع).
يعرض أولاً ما سيُحذف، ولا يحذف حتى تكتب: نعم"""
import json
import re
import sys
import time
import urllib.request

KEEP = 5
SKIP = {"makhzan1-ulama", "makhzan2-ulama", "muntaqayat-backgrounds", "muntaqayat-voices", "alaa-hamed-tafreegh"}
APP_TAG = re.compile(r"^(v\d+\.\d+\.\d+|build-\d+|poetry-\d+|\d{4}\.\d+\.\d+)$")
APP_EXT = (".apk", ".aab", ".ipa")

tty = open("/dev/tty")
print("الصق مفتاح GitHub (Token) ثم Enter:")
TOKEN = tty.readline().strip()
H = {"Authorization": "Bearer " + TOKEN, "Accept": "application/vnd.github+json", "User-Agent": "clean"}


def api(path, method="GET"):
    req = urllib.request.Request("https://api.github.com" + path, headers=H, method=method)
    with urllib.request.urlopen(req, timeout=60) as r:
        body = r.read()
        return json.loads(body) if body else None, r.headers


def pages(path):
    out, page = [], 1
    while True:
        data, _ = api(f"{path}{'&' if '?' in path else '?'}per_page=100&page={page}")
        if not data:
            return out
        out += data
        page += 1


try:
    me, _ = api("/user")
except Exception as e:
    sys.exit("المفتاح غير صحيح: " + str(e))
user = me["login"]
print("الحساب:", user)
repos = [r["name"] for r in pages("/user/repos?affiliation=owner") if r["owner"]["login"] == user]

plan = []
for name in repos:
    if name in SKIP:
        continue
    rels = pages(f"/repos/{user}/{name}/releases")
    if name == "smart-mushaf-store":
        plan += [(name, r) for r in rels if r["tag_name"].startswith("hajuri-tafsir-")]
        continue
    groups = {}
    for r in rels:
        t = r["tag_name"]
        if not APP_TAG.match(t):
            continue
        names = [a["name"] for a in r.get("assets", [])]
        if names and not all(n.endswith(APP_EXT) for n in names):
            continue
        groups.setdefault(re.sub(r"\d+", "N", t), []).append(r)
    for g in groups.values():
        g.sort(key=lambda r: r["created_at"], reverse=True)
        plan += [(name, r) for r in g[KEEP:]]

total = sum(sum(a["size"] for a in r.get("assets", [])) for _, r in plan)
by = {}
for name, _ in plan:
    by[name] = by.get(name, 0) + 1
print()
for name, n in sorted(by.items(), key=lambda x: -x[1]):
    print(f"  {name}: {n}")
print(f"\nالمجموع: {len(plan)} إصدار، نحو {total / 1e9:.1f} جيجا")
print("للحذف اكتب: نعم   (أو أي شيء آخر للإلغاء)")
if tty.readline().strip() not in ("نعم", "yes", "y"):
    sys.exit("أُلغي، لم يُحذف شيء.")
done = 0
for name, r in plan:
    try:
        api(f"/repos/{user}/{name}/releases/{r['id']}", "DELETE")
        done += 1
        if done % 25 == 0:
            print("حُذف", done)
    except Exception as e:
        print("تعذّر:", name, r["tag_name"], e)
    time.sleep(0.7)
print(f"\nتم. حُذف {done} من {len(plan)}.")
