"""App Store Connect per API: Version anlegen, Text, Build, Bilder, Einreichen.

Aufruf (im Workflow asc-store.yml):
  python asc.py status   --version 1.0.1
  python asc.py vorbereiten --version 1.0.1 --build 125 --text store/whats_new_de.txt [--bilder store/screens]
  python asc.py einreichen  --version 1.0.1
  python asc.py zurueckziehen --version 1.0.1

Braucht ASC_KEY_ID, ASC_ISSUER_ID und RUNNER_TEMP/asc/AuthKey.p8 (oder ASC_KEY_PATH).
"""
import argparse, hashlib, json, os, sys, time, urllib.error, urllib.request

import jwt

BUNDLE = "com.masdjedi.locl"
API = "https://api.appstoreconnect.apple.com"
# Bildgröße -> Anzeigetyp in App Store Connect
DISPLAY = {"iphone-6.9": "APP_IPHONE_67", "iphone-6.5": "APP_IPHONE_65", "iphone-6.3": "APP_IPHONE_61"}


def token():
    path = os.environ.get("ASC_KEY_PATH") or os.path.join(os.environ["RUNNER_TEMP"], "asc", "AuthKey.p8")
    now = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"},
                      open(path).read(), algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"]})


def call(method, path, body=None):
    url = path if path.startswith("http") else API + path
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method,
                                 headers={"Authorization": f"Bearer {token()}", "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        print(f"!! {method} {path} -> {e.code}: {e.read().decode()[:1500]}")
        raise


def app_id():
    return call("GET", f"/v1/apps?filter[bundleId]={BUNDLE}")["data"][0]["id"]


def find_version(app, version):
    vs = call("GET", f"/v1/apps/{app}/appStoreVersions?filter[platform]=IOS&limit=20")["data"]
    for v in vs:
        if v["attributes"]["versionString"] == version:
            return v
    return None


def show(app, version):
    print("== Versionen")
    for v in call("GET", f"/v1/apps/{app}/appStoreVersions?filter[platform]=IOS&limit=5")["data"]:
        a = v["attributes"]
        print(f"  {a['versionString']}: {a.get('appVersionState') or a.get('appStoreState')} release={a.get('releaseType')} id={v['id']}")
    v = find_version(app, version)
    if not v:
        print(f"Version {version} gibt es noch nicht.")
    else:
        b = call("GET", f"/v1/appStoreVersions/{v['id']}/build").get("data")
        print(f"== {version}: Build {b['attributes']['version'] if b else '-'}")
        for loc in call("GET", f"/v1/appStoreVersions/{v['id']}/appStoreVersionLocalizations")["data"]:
            print(f"  [{loc['attributes']['locale']}] Was ist neu: {loc['attributes'].get('whatsNew')!r}")
            for s in call("GET", f"/v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets")["data"]:
                n = len(call("GET", f"/v1/appScreenshotSets/{s['id']}/appScreenshots")["data"])
                print(f"    Bilder {s['attributes']['screenshotDisplayType']}: {n}")
        try:
            rd = call("GET", f"/v1/appStoreVersions/{v['id']}/appStoreReviewDetail").get("data")
            if rd:
                print("  Prüf-Notiz:", (rd["attributes"].get("notes") or "").replace("\n", " | "))
        except Exception:
            pass
    print("== Übermittlungen")
    for s in call("GET", f"/v1/reviewSubmissions?filter[app]={app}&limit=20")["data"]:
        print(f"  {s['id']}: {s['attributes'].get('state')} {s['attributes'].get('submittedDate')}")
    print("== Letzte Builds")
    for b in call("GET", f"/v1/builds?filter[app]={app}&sort=-uploadedDate&limit=5")["data"]:
        a = b["attributes"]
        print(f"  {a['version']}: {a['processingState']} hochgeladen {a['uploadedDate']} abgelaufen={a.get('expired')}")


def prepare(app, version, build, text, bilder, notiz_alt, notiz_neu):
    v = find_version(app, version)
    if not v:
        v = call("POST", "/v1/appStoreVersions", {"data": {
            "type": "appStoreVersions",
            "attributes": {"platform": "IOS", "versionString": version, "releaseType": "AFTER_APPROVAL"},
            "relationships": {"app": {"data": {"type": "apps", "id": app}}}}})["data"]
        print("Version angelegt:", version, v["id"])
    else:
        call("PATCH", f"/v1/appStoreVersions/{v['id']}", {"data": {"type": "appStoreVersions", "id": v["id"],
                                                                   "attributes": {"releaseType": "AFTER_APPROVAL"}}})
        print("Version gibt es schon:", version, v["id"])
    vid = v["id"]

    if text:
        neu = open(text).read().strip()
        for loc in call("GET", f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations")["data"]:
            call("PATCH", f"/v1/appStoreVersionLocalizations/{loc['id']}", {"data": {
                "type": "appStoreVersionLocalizations", "id": loc["id"], "attributes": {"whatsNew": neu}}})
            print("Was ist neu gesetzt:", loc["attributes"]["locale"])

    if build:
        b = None
        for _ in range(40):
            bs = call("GET", f"/v1/builds?filter[app]={app}&filter[version]={build}&limit=5")["data"]
            if bs and bs[0]["attributes"]["processingState"] == "VALID":
                b = bs[0]
                break
            print("Build", build, "noch nicht fertig:", bs[0]["attributes"]["processingState"] if bs else "fehlt")
            time.sleep(30)
        if not b:
            sys.exit(f"Build {build} nicht verarbeitet")
        if b["attributes"].get("usesNonExemptEncryption") is None:
            call("PATCH", f"/v1/builds/{b['id']}", {"data": {"type": "builds", "id": b["id"],
                                                            "attributes": {"usesNonExemptEncryption": False}}})
        call("PATCH", f"/v1/appStoreVersions/{vid}/relationships/build", {"data": {"type": "builds", "id": b["id"]}})
        print("Build gewählt:", build)

    if notiz_alt and notiz_neu:
        rd = call("GET", f"/v1/appStoreVersions/{vid}/appStoreReviewDetail").get("data")
        if rd and notiz_alt in (rd["attributes"].get("notes") or ""):
            notes = rd["attributes"]["notes"].replace(notiz_alt, notiz_neu)
            call("PATCH", f"/v1/appStoreReviewDetails/{rd['id']}", {"data": {
                "type": "appStoreReviewDetails", "id": rd["id"], "attributes": {"notes": notes}}})
            print("Prüf-Notiz angepasst")
        else:
            print("Prüf-Notiz: Text nicht gefunden, nichts geändert")

    if bilder:
        for loc in call("GET", f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations")["data"]:
            sets = {s["attributes"]["screenshotDisplayType"]: s["id"]
                    for s in call("GET", f"/v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets")["data"]}
            for ordner, typ in DISPLAY.items():
                d = os.path.join(bilder, ordner)
                if not os.path.isdir(d):
                    continue
                # Nur Größen ersetzen, die es schon gibt; 6,9 Zoll immer.
                if typ not in sets and typ != "APP_IPHONE_67":
                    continue
                sid = sets.get(typ)
                if sid:
                    for s in call("GET", f"/v1/appScreenshotSets/{sid}/appScreenshots")["data"]:
                        call("DELETE", f"/v1/appScreenshots/{s['id']}")
                else:
                    sid = call("POST", "/v1/appScreenshotSets", {"data": {
                        "type": "appScreenshotSets", "attributes": {"screenshotDisplayType": typ},
                        "relationships": {"appStoreVersionLocalization": {
                            "data": {"type": "appStoreVersionLocalizations", "id": loc["id"]}}}}})["data"]["id"]
                for f in sorted(os.listdir(d)):
                    if f.endswith(".png"):
                        upload(sid, os.path.join(d, f))
                print("Bilder", loc["attributes"]["locale"], typ, "hochgeladen")
    print("Fertig vorbereitet.")


def upload(set_id, path):
    data = open(path, "rb").read()
    s = call("POST", "/v1/appScreenshots", {"data": {
        "type": "appScreenshots", "attributes": {"fileName": os.path.basename(path), "fileSize": len(data)},
        "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": set_id}}}}})["data"]
    for op in s["attributes"]["uploadOperations"]:
        part = data[op["offset"]:op["offset"] + op["length"]]
        req = urllib.request.Request(op["url"], data=part, method=op["method"],
                                     headers={h["name"]: h["value"] for h in op["requestHeaders"]})
        urllib.request.urlopen(req).read()
    call("PATCH", f"/v1/appScreenshots/{s['id']}", {"data": {"type": "appScreenshots", "id": s["id"], "attributes": {
        "uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
    for _ in range(20):
        st = call("GET", f"/v1/appScreenshots/{s['id']}")["data"]["attributes"]["assetDeliveryState"]["state"]
        if st in ("COMPLETE", "FAILED"):
            break
        time.sleep(3)
    print("  ", os.path.basename(path), st)


def submit(app, version):
    v = find_version(app, version)
    if not v:
        sys.exit("Version fehlt")
    alle = call("GET", f"/v1/reviewSubmissions?filter[app]={app}&limit=20")["data"]
    for s in alle:
        print("  Übermittlung", s["id"], s["attributes"].get("state"))
        # Nach "Ungültige Binärdatei" hängt die alte Übermittlung offen: zurückziehen.
        if s["attributes"].get("state") in ("UNRESOLVED_ISSUES", "WAITING_FOR_REVIEW"):
            try:
                call("PATCH", f"/v1/reviewSubmissions/{s['id']}", {"data": {"type": "reviewSubmissions", "id": s["id"],
                                                                           "attributes": {"canceled": True}}})
                print("  -> zurückgezogen")
                time.sleep(20)
            except urllib.error.HTTPError:
                pass
    subs = [s for s in alle if s["attributes"].get("state") == "READY_FOR_REVIEW"]
    sub = subs[0] if subs else call("POST", "/v1/reviewSubmissions", {"data": {
        "type": "reviewSubmissions", "attributes": {"platform": "IOS"},
        "relationships": {"app": {"data": {"type": "apps", "id": app}}}}})["data"]
    try:
        call("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
            "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub["id"]}},
            "appStoreVersion": {"data": {"type": "appStoreVersions", "id": v["id"]}}}}})
    except urllib.error.HTTPError:
        print("(Version steckt evtl. schon in der Übermittlung)")
    call("PATCH", f"/v1/reviewSubmissions/{sub['id']}", {"data": {"type": "reviewSubmissions", "id": sub["id"],
                                                                 "attributes": {"submitted": True}}})
    print("EINGEREICHT, Übermittlung", sub["id"])
    # Apple setzt "Ungültige Binärdatei" binnen Minuten: 12 Min beobachten.
    for i in range(24):
        time.sleep(30)
        a = call("GET", f"/v1/appStoreVersions/{v['id']}")["data"]["attributes"]
        print(f"  +{(i + 1) * 30}s {a.get('appVersionState') or a.get('appStoreState')}")


def withdraw(app, version):
    for s in call("GET", f"/v1/reviewSubmissions?filter[app]={app}&limit=20")["data"]:
        if s["attributes"]["state"] in ("WAITING_FOR_REVIEW", "IN_REVIEW", "UNRESOLVED_ISSUES", "READY_FOR_REVIEW"):
            call("PATCH", f"/v1/reviewSubmissions/{s['id']}", {"data": {"type": "reviewSubmissions", "id": s["id"],
                                                                       "attributes": {"canceled": True}}})
            print("Übermittlung zurückgezogen:", s["id"])


if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("aktion")
    p.add_argument("--version", required=True)
    p.add_argument("--build", default="")
    p.add_argument("--text", default="")
    p.add_argument("--bilder", default="")
    p.add_argument("--notiz-alt", default="")
    p.add_argument("--notiz-neu", default="")
    a = p.parse_args()
    app = app_id()
    if a.aktion == "vorbereiten":
        prepare(app, a.version, a.build, a.text, a.bilder, a.notiz_alt, a.notiz_neu)
    elif a.aktion == "einreichen":
        submit(app, a.version)
    elif a.aktion == "zurueckziehen":
        withdraw(app, a.version)
    show(app, a.version)
