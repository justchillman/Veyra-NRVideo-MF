#!/usr/bin/env python3
"""Inventory a local fork candidate and check donor claims; never approve a release.

Output is an audit manifest outside the candidate, not an updater/launcher manifest.
SHA-256 identity is evidence of matching bytes, not redistribution permission.
"""
import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import subprocess
import zipfile

DONOR_SHA256 = "33570e6958582fc73304f470ec5e0d1b88c1d7225cb042a5ee521b286eca5e4e"
DONOR_ROOT = "Veyra-2.2.5-NVIDIA-win64-portable/"
DONOR_PREFIX = DONOR_ROOT + "app/"


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def safe_file(root, name):
    p = PurePosixPath(name)
    if not name or p.is_absolute() or ".." in p.parts or "\\" in name or ":" in name:
        raise ValueError(f"unsafe manifest path: {name!r}")
    path = root.joinpath(*p.parts)
    if not path.resolve().is_relative_to(root.resolve()):
        raise ValueError(f"manifest path escapes app: {name}")
    return path


def check_manifest(app, manifest_name):
    manifest = json.loads((app / manifest_name).read_text(encoding="utf-8-sig"))
    results = []
    for row in manifest.get("files", []):
        p = safe_file(app, row["path"])
        actual = digest(p) if p.is_file() else None
        expected = row["sha256"].lower()
        results.append({"path": row["path"], "expectedSha256": expected,
                        "actualSha256": actual, "matches": actual == expected})
    return results


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--candidate", type=Path, required=True, help="Portable package root")
    parser.add_argument("--donor", type=Path, required=True, help="Official upstream portable ZIP")
    parser.add_argument("--output", type=Path, required=True, help="Audit JSON outside the candidate")
    parser.add_argument("--build-snapshot", default=None,
                        help="Claimed build commit, if independently established; not verified by this audit")
    args = parser.parse_args()
    root = args.candidate.resolve(strict=True)
    app = (root / "app").resolve(strict=True)
    output = args.output.resolve()
    if output.is_relative_to(root):
        raise SystemExit("audit output must be outside the candidate")
    if digest(args.donor) != DONOR_SHA256:
        raise SystemExit("official donor ZIP SHA-256 mismatch")
    with zipfile.ZipFile(args.donor) as archive:
        official = json.loads(archive.read(DONOR_PREFIX + "package-manifest.json"))
        official_rows = {row["path"]: row for row in official["files"]}
        # The upstream manifest omits itself and may omit updater components;
        # compare those directly against the verified archive, not against an
        # absent manifest row, so unmodified donor files are not mislabeled.
        for info in archive.infolist():
            if info.is_dir() or not info.filename.startswith(DONOR_PREFIX):
                continue
            name = info.filename[len(DONOR_PREFIX):]
            if name not in official_rows:
                safe_file(app, name)
                with archive.open(info) as stream:
                    sha = hashlib.file_digest(stream, "sha256").hexdigest()
                official_rows[name] = {"path": name, "sha256": sha}
        root_donor = {}
        for info in archive.infolist():
            if info.is_dir() or not info.filename.startswith(DONOR_ROOT):
                continue
            name = info.filename[len(DONOR_ROOT):]
            if "/" not in name:
                with archive.open(info) as stream:
                    root_donor[name] = hashlib.file_digest(stream, "sha256").hexdigest()
    root_rows = []
    ephemeral_root = []
    for path in sorted(root.iterdir()):
        if path.is_symlink():
            raise SystemExit(f"symlink not allowed: {path}")
        if not path.is_file():
            continue
        if path.name == ".veyra-running.lock" or path.name == "TEST-BUILD-MANIFEST.json":
            ephemeral_root.append(path.name)
            continue
        sha = digest(path)
        root_rows.append({"path": path.name, "size": path.stat().st_size, "sha256": sha,
                          "origin": "matches-official-donor" if root_donor.get(path.name) == sha else "modified-or-added"})
    rows = []
    for path in sorted(app.rglob("*")):
        if path.is_symlink():
            raise SystemExit(f"symlink not allowed: {path}")
        if not path.is_file():
            continue
        name = path.relative_to(app).as_posix()
        if "logs" in {part.casefold() for part in path.relative_to(app).parts}:
            continue
        sha = digest(path)
        record = official_rows.get(name)
        origin = "matches-official-donor" if record and sha == record["sha256"].lower() else "modified-or-added"
        rows.append({"path": "app/" + name, "size": path.stat().st_size,
                     "sha256": sha, "origin": origin})
    ffmpeg = json.loads((app / "licenses/FFMPEG-VEYRA-BUILD.json").read_text(encoding="utf-8-sig"))
    ffmpeg_rows = []
    for row in ffmpeg["files"]:
        path = safe_file(app, row["name"])
        actual = digest(path) if path.is_file() else None
        ffmpeg_rows.append({"path": row["name"], "expectedSha256": row["sha256"].lower(),
                            "actualSha256": actual, "matches": actual == row["sha256"].lower()})
    runtime = {name: check_manifest(app, name) for name in (
        "release-runtime-manifest.json", "vfg-runtime-manifest.json")}
    repo = Path(__file__).resolve().parents[1]
    head = subprocess.check_output(["git", "-C", str(repo), "rev-parse", "HEAD"], text=True).strip()
    dirty = bool(subprocess.check_output(["git", "-C", str(repo), "status", "--porcelain"], text=True).strip())
    blocked = ["MF snapshot authorship and distribution terms require confirmation",
               "FFmpeg corresponding source/build recipe and accurate notices require verification",
               "Third-party runtime redistribution terms and corresponding source require review",
               "Fork-specific portable manifest, updater channel and clean distribution stage are not prepared"]
    if any(not row["matches"] for row in ffmpeg_rows):
        blocked.append("Packaged FFmpeg DLLs do not match the packaged FFmpeg build notice")
    for name, results in runtime.items():
        if any(not row["matches"] for row in results):
            blocked.append(f"Runtime files do not match {name}")
    result = {
        "schema": 1, "type": "fork-candidate-audit-not-a-release-manifest", "releaseReady": False,
        "sourceHeadObservedAtAudit": head, "sourceWorktreeDirtyAtAudit": dirty,
        "claimedBuildSnapshotUnverified": args.build_snapshot,
        "donor": {"source": "https://github.com/Likely7/Veyra-NRVideo/releases/tag/v2.2.5",
                  "archiveSha256": DONOR_SHA256, "officialManifestBaseCommit": official.get("baseCommit")},
        "scope": "All regular app files except logs, plus top-level root files; profiles and user data excluded",
        "rootFiles": root_rows, "excludedEphemeralRootFiles": ephemeral_root,
        "identityIsNotRedistributionPermission": True,
        "upstreamManifestIsNotAForkManifest": True,
        "ffmpegNoticeChecks": ffmpeg_rows, "runtimeManifestChecks": runtime,
        "blockers": blocked, "files": rows,
    }
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(result, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Wrote {output}: {len(rows)} files; {len(blocked)} release blockers")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
