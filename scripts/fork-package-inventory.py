#!/usr/bin/env python3
"""Create/verify a fork payload inventory, never an updater or release approval.

Use only on a clean, unexecuted staging directory: the inventory intentionally
includes every regular file, apart from itself. Any change, including generated
user data, fails verification. It is not a signature or a license assessment.
"""
import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath

MANIFEST = "fork-package-inventory.json"


def file_hash(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def inventory(root):
    rows = []
    for path in sorted(root.rglob("*")):
        if path.is_symlink() or (hasattr(path, "is_junction") and path.is_junction()):
            raise ValueError(f"link or junction not allowed: {path}")
        if not path.is_file():
            continue
        rel = path.relative_to(root).as_posix()
        if rel == MANIFEST:
            continue
        rows.append({"path": rel, "size": path.stat().st_size, "sha256": file_hash(path)})
    return sorted(rows, key=lambda row: row["path"])


def validate_rows(rows):
    seen = set()
    for row in rows:
        if not isinstance(row, dict):
            raise ValueError("invalid inventory row")
        name = row.get("path")
        if not isinstance(name, str) or not name or "\\" in name or ":" in name:
            raise ValueError(f"invalid path: {name!r}")
        p = PurePosixPath(name)
        if p.is_absolute() or any(part in (".", "..") for part in name.split("/")) or p.as_posix() != name or name == MANIFEST:
            raise ValueError(f"invalid path: {name!r}")
        if name.casefold() in seen:
            raise ValueError(f"duplicate path: {name!r}")
        seen.add(name.casefold())
        if type(row.get("size")) is not int or row["size"] < 0:
            raise ValueError(f"invalid size: {name!r}")
        sha = row.get("sha256")
        if not isinstance(sha, str) or len(sha) != 64 or any(c not in "0123456789abcdef" for c in sha):
            raise ValueError(f"invalid SHA-256: {name!r}")


def create(root, source_description):
    destination = root / MANIFEST
    if destination.exists() or destination.is_symlink():
        raise ValueError("inventory already exists; refusing to overwrite")
    rows = inventory(root)
    validate_rows(rows)
    return {"schema": 1, "type": "fork-payload-inventory-not-updater-manifest",
            "releaseReady": False, "sourceDescriptionUnverified": source_description,
            "notes": "Hashes identify bytes, not rights or tested behavior; this file is not signed.",
            "files": rows}


def verify(root, manifest):
    if not isinstance(manifest, dict) or manifest.get("schema") != 1 or manifest.get("type") != "fork-payload-inventory-not-updater-manifest" or manifest.get("releaseReady") is not False:
        raise ValueError("invalid inventory metadata")
    rows = manifest.get("files")
    if not isinstance(rows, list):
        raise ValueError("invalid inventory files")
    validate_rows(rows)
    actual = inventory(root)
    return sorted(rows, key=lambda row: row["path"]) == actual


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("create", "verify"))
    parser.add_argument("root", type=Path)
    parser.add_argument("--source-description", default="not recorded")
    args = parser.parse_args()
    root = args.root.resolve(strict=True)
    if not root.is_dir():
        parser.error("root is not a directory")
    target = root / MANIFEST
    try:
        if args.action == "create":
            data = create(root, args.source_description)
            with target.open("x", encoding="utf-8", newline="\n") as stream:
                json.dump(data, stream, ensure_ascii=False, indent=2)
                stream.write("\n")
            print(f"Created {target}: {len(data['files'])} files; NOT a release manifest")
        else:
            if target.is_symlink():
                raise ValueError("inventory cannot be a symlink")
            data = json.loads(target.read_text(encoding="utf-8"))
            if not verify(root, data):
                raise ValueError("payload differs from inventory")
            print(f"Verified {target}: {len(data['files'])} files")
    except (ValueError, OSError, json.JSONDecodeError) as exc:
        print(f"Inventory error: {exc}")
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
