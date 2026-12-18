"""Shows what Apple reported about the latest uploads (the same errors and
warnings it sends by email). Read-only.

    appstore_status.py                 list the latest uploads and builds
    appstore_status.py --wait 5.1      wait for that build and fail if Apple rejects it
"""
import base64, json, os, subprocess, sys, tempfile, time, urllib.error, urllib.parse, urllib.request

def b64(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=")

def token():
    now = int(time.time())
    header = {"alg": "ES256", "kid": os.environ["ASC_KEY_ID"].strip(), "typ": "JWT"}
    claims = {"iss": os.environ["ASC_ISSUER_ID"].strip(), "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"}
    signing = b64(json.dumps(header).encode()) + b"." + b64(json.dumps(claims).encode())
    with tempfile.NamedTemporaryFile("w", suffix=".p8") as key:
        key.write(os.environ["ASC_KEY_P8"].strip() + "\n")
        key.flush()
        der = subprocess.run(["openssl", "dgst", "-sha256", "-sign", key.name],
                             input=signing, capture_output=True, check=True).stdout
    # DER SEQUENCE of two INTEGERs -> raw r || s
    pos, parts = 2, []
    for _ in range(2):
        length = der[pos + 1]
        parts.append(int.from_bytes(der[pos + 2:pos + 2 + length], "big").to_bytes(32, "big"))
        pos += 2 + length
    return (signing + b"." + b64(b"".join(parts))).decode()

def get(path, **params):
    url = "https://api.appstoreconnect.apple.com/v1/" + path
    if params:
        url += "?" + urllib.parse.urlencode(params)
    request = urllib.request.Request(url, headers={"Authorization": "Bearer " + token()})
    try:
        return json.load(urllib.request.urlopen(request, timeout=30))
    except urllib.error.HTTPError as error:
        print(path, "->", error.code, error.read().decode()[:1500])
        return {"data": []}

apps = get("apps", **{"filter[bundleId]": os.environ["BUNDLE_ID"]})["data"]
if not apps:
    raise SystemExit("No app record found for " + os.environ["BUNDLE_ID"])
app = apps[0]
print("App:", app["attributes"]["name"], app["attributes"]["bundleId"])



def uploads():
    return [u["attributes"] for u in get("apps/%s/buildUploads" % app["id"], limit=20)["data"]]

def show(upload):
    state = upload.get("state") or {}
    print("\n%s (%s): %s" % (upload["cfBundleShortVersionString"], upload["cfBundleVersion"], state.get("state")))
    for kind in ("errors", "warnings", "infos"):
        for issue in state.get(kind) or []:
            print("  %s %s: %s" % (kind[:-1].upper(), issue.get("code"), issue.get("description")))

if len(sys.argv) == 3 and sys.argv[1] == "--wait":
    deadline = time.time() + 25 * 60
    while True:
        found = [u for u in uploads() if u["cfBundleVersion"] == sys.argv[2]]
        state = (found[0].get("state") or {}).get("state") if found else None
        if state in ("COMPLETE", "FAILED"):
            show(found[0])
            sys.exit(0 if state == "COMPLETE" else "Apple rejected this build")
        if time.time() > deadline:
            sys.exit("Apple is still processing this build (%s); run the App Store status workflow later" % state)
        time.sleep(20)

print("\n== Uploads")
for upload in uploads():
    show(upload)

print("\n== Builds")
for build in get("builds", **{"filter[app]": app["id"], "limit": 10, "sort": "-uploadedDate"})["data"]:
    a = build["attributes"]
    print(a["version"], a["processingState"], a["uploadedDate"], "expired" if a["expired"] else "", a.get("buildAudienceType"))
