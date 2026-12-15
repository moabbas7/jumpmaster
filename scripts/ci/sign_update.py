#!/usr/bin/env python3
"""Write and sign the update manifest for a release (design: src/jumpmaster/update.py).

    python3 scripts/ci/sign_update.py manifest <version> <assets-dir> [--team-id ID]
    python3 scripts/ci/sign_update.py keygen <private-key-file> <update_keys.json> [--id ID]

`manifest` writes jumpmaster-update.json and jumpmaster-update.json.sig into
<assets-dir> for the installers found there, signed with the Ed25519 private
key (base64 of the raw 32 bytes) in the JUMPMASTER_UPDATE_SIGNING_KEY
environment variable. It then verifies the signature against the public keys
shipped in this tree and fails if they do not match, so a release can never
carry a manifest the app would refuse (or one signed by a different key).

`keygen` makes a new key pair: the private key goes to a new 0600 file
(never printed, never overwritten), the public key replaces the keys in
update_keys.json. Keep the private key out of the repository.
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import json
import os
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "src"))
ENV = "JUMPMASTER_UPDATE_SIGNING_KEY"
# platform -> the release asset name (the same names update.py and install.sh expect)
NAMES = {
    "macos-arm64": "Jumpmaster-macOS.dmg",
    "windows-x64": "Jumpmaster-windows-x64.msi",
    "linux-x86_64": "Jumpmaster-linux-x86_64.AppImage",
}


def private_key(text: str):
    from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey

    try:
        raw = base64.b64decode("".join(text.split()), validate=True)
    except ValueError:
        raw = b""
    if len(raw) != 32:
        raise SystemExit(f"{ENV} is not the base64 of a raw 32-byte Ed25519 private key")
    return Ed25519PrivateKey.from_private_bytes(raw)


def build_manifest(version: str, assets: Path, repo: str, team_id: str | None, published: str) -> dict:
    found = {}
    for platform, name in NAMES.items():
        path = assets / name
        if not path.is_file():
            continue
        entry = {"name": name, "sha256": hashlib.sha256(path.read_bytes()).hexdigest(), "size": path.stat().st_size}
        if platform == "macos-arm64":
            entry["team_id"] = team_id
        if platform == "windows-x64":
            entry["publisher"] = None
        found[platform] = entry
    if not found:
        raise SystemExit(f"no installer in {assets} (looked for {', '.join(NAMES.values())})")
    return {
        "schema": 1,
        "version": version,
        "tag": f"v{version}",
        "published": published,
        "notes_url": f"https://github.com/{repo}/releases/tag/v{version}",
        "assets": found,
    }


def cmd_manifest(args) -> int:
    from jumpmaster import update

    key = private_key(os.environ.get(ENV, ""))
    published = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
    manifest = build_manifest(args.version, Path(args.assets), update.FEED_REPO, args.team_id, published)
    data = (json.dumps(manifest, indent=2) + "\n").encode()
    signature = base64.b64encode(key.sign(data)) + b"\n"
    # The app's own checks, with the keys this tree ships: schema, then signature.
    update.parse_manifest(data)
    update.verify_signature(data, signature, update.load_keys())
    out = Path(args.assets)
    (out / update.MANIFEST_NAME).write_bytes(data)
    (out / update.SIGNATURE_NAME).write_bytes(signature)
    print(f"signed {update.MANIFEST_NAME} for v{args.version}: {', '.join(manifest['assets'])}")
    return 0


def cmd_keygen(args) -> int:
    from cryptography.hazmat.primitives import serialization
    from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey

    priv_path = Path(args.private).expanduser()
    if priv_path.exists():
        raise SystemExit(f"{priv_path} exists; not overwriting a signing key")
    key = Ed25519PrivateKey.generate()
    raw = serialization.Encoding.Raw
    priv = key.private_bytes(raw, serialization.PrivateFormat.Raw, serialization.NoEncryption())
    pub = key.public_key().public_bytes(raw, serialization.PublicFormat.Raw)
    priv_path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    fd = os.open(priv_path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(fd, "wb") as fh:
        fh.write(base64.b64encode(priv) + b"\n")
    entry = {"id": args.id, "ed25519": base64.b64encode(pub).decode()}
    Path(args.public).write_text(json.dumps({"schema": 1, "keys": [entry]}, indent=2) + "\n")
    print(f"public key {entry['ed25519']} (id {args.id}) -> {args.public}; private key -> {priv_path} (0600)")
    return 0


def main(argv: list[str]) -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)
    m = sub.add_parser("manifest")
    m.add_argument("version")
    m.add_argument("assets")
    m.add_argument("--team-id", default=None)
    m.set_defaults(func=cmd_manifest)
    k = sub.add_parser("keygen")
    k.add_argument("private")
    k.add_argument("public")
    k.add_argument("--id", default=time.strftime("%Y-%m"))
    k.set_defaults(func=cmd_keygen)
    args = p.parse_args(argv)
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
