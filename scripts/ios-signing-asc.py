#!/usr/bin/env python3
"""App Store Connect API helpers for scripts/ios-signing-setup.sh.

  certificate <csr.pem> <out.cer>
      issue an Apple Distribution certificate for the CSR
  profiles <identity-sha1> <certs.txt> <out.json>
      make sure the app, keyboard and widgets have an active App Store profile
      for that identity's certificate (reused if one exists, else created and
      checked before older Flusso profiles of the same bundle are retired),
      install them for Xcode and write {bundle id: profile UUID} to out.json.
      certs.txt is `security find-certificate -a -Z -p <keychain>` output.

Reads ASC_KEY_PATH / ASC_KEY_ID / ASC_ISSUER_ID; never prints secrets.
"""
import base64
import json
import os
import plistlib
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

import jwt

API = "https://api.appstoreconnect.apple.com"
BUNDLES = ["dev.igol.flusso", "dev.igol.flusso.keyboard", "dev.igol.flusso.widgets"]
NEEDS_GROUP = {"dev.igol.flusso", "dev.igol.flusso.keyboard"}
GROUP = "group.dev.igol.flusso"
PROFILE_DIRS = [
    Path.home() / "Library/MobileDevice/Provisioning Profiles",
    Path.home() / "Library/Developer/Xcode/UserData/Provisioning Profiles",
]


def token() -> str:
    key = Path(os.environ["ASC_KEY_PATH"]).read_text()
    now = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 1100, "aud": "appstoreconnect-v1"},
                      key, algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"]})


def call(method: str, path: str, body=None):
    url = path if path.startswith("http") else API + path
    req = urllib.request.Request(url, method=method,
                                 data=json.dumps(body).encode() if body is not None else None,
                                 headers={"Authorization": "Bearer " + token(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        raw = e.read()
        detail = json.loads(raw).get("errors", [{}])[0].get("detail", "") if raw else ""
        raise SystemExit(f"App Store Connect {method} {url.split('?')[0].replace(API, '')} failed: HTTP {e.code} {detail}")


def all_pages(path: str) -> list:
    items, url = [], path
    while url:
        page = call("GET", url)
        items += page["data"]
        url = page.get("links", {}).get("next")
    return items


def certificate(csr_path: str, out_path: str) -> None:
    out = call("POST", "/v1/certificates", {"data": {"type": "certificates", "attributes": {
        "certificateType": "DISTRIBUTION", "csrContent": Path(csr_path).read_text()}}})
    a = out["data"]["attributes"]
    Path(out_path).write_bytes(base64.b64decode(a["certificateContent"]))
    print(f"Issued {a['name']} ({out['data']['id']}), expires {a['expirationDate'][:10]}")


def identity_serial(sha1: str, certs_txt: str) -> str:
    """Serial number of the certificate with this SHA-1, from `security find-certificate -Z -p`."""
    text = Path(certs_txt).read_text()
    for block in re.split(r"(?=SHA-256 hash:)", text):
        m = re.search(r"SHA-1 hash: ([0-9A-F]+)", block)
        pem = re.search(r"-----BEGIN CERTIFICATE-----.*?-----END CERTIFICATE-----", block, re.S)
        if m and pem and m.group(1).upper() == sha1.upper():
            out = subprocess.run(["openssl", "x509", "-noout", "-serial"], input=pem.group(0),
                                 capture_output=True, text=True, check=True).stdout
            return out.strip().split("=")[-1].upper().lstrip("0")
    raise SystemExit("The signing identity's certificate is not in the keychain.")


def groups_of(content: bytes):
    decoded = plistlib.loads(subprocess.run(["security", "cms", "-D"], input=content, capture_output=True, check=True).stdout)
    return decoded["Entitlements"].get("com.apple.security.application-groups")


def install(content: bytes, uuid: str) -> None:
    for d in PROFILE_DIRS:
        d.mkdir(parents=True, exist_ok=True)
        tmp = d / f".{uuid}.tmp"
        tmp.write_bytes(content)
        tmp.replace(d / f"{uuid}.mobileprovision")


def profiles(sha1: str, certs_txt: str, out_json: str) -> None:
    serial = identity_serial(sha1, certs_txt)
    certs = all_pages("/v1/certificates?limit=200&fields[certificates]=serialNumber,certificateType")
    cert_id = next((c["id"] for c in certs if c["attributes"]["certificateType"] == "DISTRIBUTION"
                    and c["attributes"]["serialNumber"].upper().lstrip("0") == serial), None)
    if not cert_id:
        raise SystemExit("No App Store Connect certificate matches the keychain's distribution identity.")
    bundles = call("GET", "/v1/bundleIds?limit=10&filter[identifier]=" + ",".join(BUNDLES))["data"]
    ids = {b["attributes"]["identifier"]: b["id"] for b in bundles}
    missing = [b for b in BUNDLES if b not in ids]
    if missing:
        raise SystemExit(f"Bundle IDs not registered: {', '.join(missing)}")

    chosen = {}
    for ident in BUNDLES:
        existing = all_pages(f"/v1/bundleIds/{ids[ident]}/profiles?limit=200"
                             "&fields[profiles]=name,profileType,profileState,uuid,profileContent")
        app_store = [p for p in existing if p["attributes"]["profileType"] == "IOS_APP_STORE"]
        keep = None
        for p in app_store:
            a = p["attributes"]
            if a["profileState"] != "ACTIVE":
                continue
            try:  # Xcode-managed profiles can't be read through the API: skip them
                cert_ids = {c["id"] for c in call("GET", f"/v1/profiles/{p['id']}/certificates?fields[certificates]=name")["data"]}
            except SystemExit:
                continue
            content = base64.b64decode(a["profileContent"])
            if cert_id in cert_ids and (ident not in NEEDS_GROUP or GROUP in (groups_of(content) or [])):
                keep = p
                break
        if keep is None:
            name = f"Flusso App Store {ident} {time.strftime('%Y%m%d-%H%M%S')}"
            keep = call("POST", "/v1/profiles", {"data": {"type": "profiles",
                "attributes": {"name": name, "profileType": "IOS_APP_STORE"},
                "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": ids[ident]}},
                                  "certificates": {"data": [{"type": "certificates", "id": cert_id}]}}}})["data"]
            content = base64.b64decode(keep["attributes"]["profileContent"])
            if ident in NEEDS_GROUP and GROUP not in (groups_of(content) or []):
                raise SystemExit(f"The new profile for {ident} lacks {GROUP}: assign the App Group to the identifier first.")
        a = keep["attributes"]
        install(base64.b64decode(a["profileContent"]), a["uuid"])
        chosen[ident] = a["uuid"]
        # Retire only older Flusso App Store profiles of this bundle.
        for p in app_store:
            if p["id"] != keep["id"] and p["attributes"]["name"].startswith(f"Flusso App Store {ident}"):
                call("DELETE", f"/v1/profiles/{p['id']}")
        print(f"{ident}: profile {a['uuid']} ({a['name']})")

    Path(out_json).parent.mkdir(parents=True, exist_ok=True)
    Path(out_json).write_text(json.dumps(chosen, indent=1) + "\n")


if __name__ == "__main__":
    if len(sys.argv) == 4 and sys.argv[1] == "certificate":
        certificate(sys.argv[2], sys.argv[3])
    elif len(sys.argv) == 5 and sys.argv[1] == "profiles":
        profiles(sys.argv[2], sys.argv[3], sys.argv[4])
    else:
        raise SystemExit(__doc__)
