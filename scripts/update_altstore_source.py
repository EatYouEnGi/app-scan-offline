#!/usr/bin/env python3
"""Cập nhật tệp nguồn AltStore / SideStore (altstore/source.json) cho ScanD.

Đọc thông tin trực tiếp từ IPA vừa build (bundle id, phiên bản, iOS tối thiểu,
quyền riêng tư) rồi thêm phiên bản mới lên đầu danh sách `versions`.

Cách dùng (CI):
  python3 scripts/update_altstore_source.py \
      --ipa build/ios/ipa_out/AppScan-iOS-16Plus.ipa \
      --download-url https://github.com/<owner>/<repo>/releases/download/<tag>/ScanD.ipa \
      --notes "Mô tả thay đổi" \
      --source altstore/source.json
"""

from __future__ import annotations

import argparse
import datetime as dt
import json
import os
import plistlib
import re
import sys
import zipfile

MAX_VERSIONS = 10  # Giữ lịch sử 10 bản gần nhất để người dùng có thể quay lại bản cũ.


def read_app_info(ipa_path: str) -> dict:
    with zipfile.ZipFile(ipa_path) as z:
        plist_name = next(
            (
                n
                for n in z.namelist()
                if re.fullmatch(r"Payload/[^/]+\.app/Info\.plist", n)
            ),
            None,
        )
        if plist_name is None:
            sys.exit("Không tìm thấy Info.plist trong IPA")
        info = plistlib.loads(z.read(plist_name))

    privacy = {
        k: v
        for k, v in info.items()
        if k.startswith("NS") and k.endswith("UsageDescription") and isinstance(v, str)
    }
    return {
        "bundleIdentifier": info["CFBundleIdentifier"],
        "version": str(info.get("CFBundleShortVersionString", "1.0.0")),
        "buildVersion": str(info.get("CFBundleVersion", "1")),
        "minOSVersion": str(info.get("MinimumOSVersion", "16.0")),
        "privacy": privacy,
    }


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--ipa", required=True)
    ap.add_argument("--download-url", required=True)
    ap.add_argument("--notes", default="")
    ap.add_argument("--source", default="altstore/source.json")
    args = ap.parse_args()

    meta = read_app_info(args.ipa)
    size = os.path.getsize(args.ipa)

    with open(args.source, encoding="utf-8") as f:
        source = json.load(f)

    app = source["apps"][0]
    app["bundleIdentifier"] = meta["bundleIdentifier"]
    app.setdefault("appPermissions", {})
    app["appPermissions"]["entitlements"] = app["appPermissions"].get("entitlements", [])
    app["appPermissions"]["privacy"] = meta["privacy"]

    new_version = {
        "version": meta["version"],
        "buildVersion": meta["buildVersion"],
        "date": dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "localizedDescription": args.notes.strip() or f"ScanD {meta['version']}",
        "downloadURL": args.download_url,
        "size": size,
        "minOSVersion": meta["minOSVersion"],
    }

    # Cùng version + build -> thay thế (build lại), không tạo bản trùng.
    versions = [
        v
        for v in app.get("versions", [])
        if not (
            v.get("version") == new_version["version"]
            and str(v.get("buildVersion")) == new_version["buildVersion"]
        )
    ]
    app["versions"] = [new_version, *versions][:MAX_VERSIONS]

    with open(args.source, "w", encoding="utf-8") as f:
        json.dump(source, f, ensure_ascii=False, indent=2)
        f.write("\n")

    print(
        f"AltStore source updated: {meta['bundleIdentifier']} "
        f"{meta['version']} ({meta['buildVersion']}), {size} bytes"
    )


if __name__ == "__main__":
    main()
