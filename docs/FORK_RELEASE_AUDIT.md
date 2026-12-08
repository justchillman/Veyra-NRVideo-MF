# Fork release audit — 2026-12-08

**Status: NOT READY FOR PUBLIC BINARY DISTRIBUTION.** This is an engineering
provenance and identity audit, not a legal opinion. Matching hashes or an
upstream distributor's authorization do not themselves establish this fork's
rights to redistribute third-party components.

## Scope and evidence

- Fork `main` at the time of this audit: `392bc91ea685453fd48b645318ebb20c544f772b`.
  Its tree matches the tested snapshot `c93b363a233d11bcc88e8c6fc23bbf3f5e9726ce`.
- The local NVIDIA test candidate starts from the official Veyra 2.2.5 standard
  portable ZIP, SHA-256 `33570e6958582fc73304f470ec5e0d1b88c1d7225cb042a5ee521b286eca5e4e`;
  the hash matches the official release's `SHA256SUMS.txt` and GitHub release
  asset digest. Fork binaries, QML, shaders, FFmpeg DLLs and libdovi were then
  overlaid. It is therefore **not** the original upstream package.
- `scripts/audit-fork-candidate.py` writes a separate, non-release audit JSON
  with SHA-256 and byte count per app file and root file, compares bytes with
  the verified donor, and checks packaged FFmpeg and runtime claims. It excludes
  logs and test profiles. The observed local results are in
  `E:/项目/Veyra/reports/pi-mf-225/fork-candidate-audit.json` and
  `fork-corrected-notice-audit.json`. These are not updater manifests and
  deliberately set `releaseReady` to false.
- The candidate retains upstream `app/package-manifest.json`, the upstream
  launcher and updater configuration. The manifest still claims an upstream
  base commit and release-ready status, but its file records do **not** describe
  the modified fork. Never publish the candidate or use that manifest as a fork
  manifest. Do not use its upstream launcher or updater with modified files.

## Media Foundation code

`docs/MF_PROTOTYPE_PROVENANCE.md` records the local MF snapshot and SHA-256
identities. A local Codex session records writing the first MF video files into
PushFPS 4.5.9 in response to the user's request; another records adding the MF
buffer helper to the local PushFPS 4.6.0 tree. The official PushFPS `v4.6.0`
Git tree (`4439f630b0570a5280cd1dd33691e8bdb605c806`) does not contain those
three `MfCapture*` files. The local snapshot is a modified snapshot, not an
unmodified official release. Session evidence does not prove complete authorship,
independent creation of every segment, or third-party rights. Review the full
lineage, any external source material and the intended licensing for local
contributions; preserve notices and provide corresponding source. **Do not
attribute the local MF additions to upstream PushFPS without evidence.**

## FFmpeg, dav1d and zlib

The tested candidate overlays six FFmpeg DLLs from a local 9.0.1 prefix, but
retained the 2.2.5 donor's 9.0.2 `licenses/FFMPEG-VEYRA-BUILD.json`. All six
FFmpeg entries therefore fail the original candidate's notice hash checks.

The seven listed FFmpeg/dav1d DLLs in the candidate match the **Veyra 2.2.1**
build notice by SHA-256. The local 2.2.1 donor archive has SHA-256
`e09150d1594aa9416fa27457a42b4d50b5d814e05471216bef95b9303544386b`, matching
its retained checksum file; the FFmpeg notice and nine related FFmpeg/dav1d/zlib
notices were byte-compared to that archive. The upstream 2.2.1 corresponding
source asset `FFmpeg-9.0.1-PS5-reference-pool-source.zip` was downloaded from
the official source release and matches its GitHub SHA-256
`36ab8f0806c1d3487149356b5d8e6016940909de639b4d7337391d01b8617a02`.
The h264 decoder header, reference-pool source and patch hashes in that archive
match the 2.2.1 build notice. The separately listed deinterlace source archive
matches SHA-256 `f993629b6587bac09d26c3b365b59f009edd01e539c79436aae7775fc4448152`.
These are strong identity/provenance clues, not a reproducible-build proof or a
complete determination of every corresponding-source obligation.

An **isolated audit copy**, not the user's tested candidate, has those ten
verified 2.2.1 notice files substituted; its FFmpeg notice checks pass 7/7. Five
`runtime_local` binary dependencies were restored only after matching their
upstream runtime records. No user profile was copied. This audit copy remains
non-release: its launcher/package manifest is still from upstream, and all
other release blockers remain.

## Runtime identity and licensing

In the local audit copy, 52/52 rows in `release-runtime-manifest.json` and 5/5
rows in `vfg-runtime-manifest.json` match their listed SHA-256 values. These are
upstream identities, not a fork redistribution grant. In particular the donor
VFG manifest itself records `publicDistributionAudited: false` and refers to a
historical user authorization for an upstream release; neither settles rights
for this fork. The package includes NVIDIA proprietary runtimes and their
license texts; applicable distribution, model, benchmark and GPL-combination
terms require component-specific review. Veyra's `NOTICE.md` describes additional
GPL section 7 permissions but explicitly does not grant third-party SDK or
runtime redistribution rights. Verify NVIDIA, Microsoft, Intel, AMD, Qt,
FFmpeg, libdovi and every other distributed component and its notices/source
before publication. The NVIDIA standard package does not contain the optional
RadioSub databases.

## Release blockers

1. Confirm the MF additions' source lineage, relevant third-party sources and
   applicable distribution terms, and record appropriate provenance/notices.
2. Assemble a clean fork stage from the tested commit; include the *matching*
   FFmpeg/dav1d/zlib notices and corresponding source/patches and verify libdovi.
3. Complete the per-component runtime/model license and redistribution review;
   do not treat donor hashes, licenses bundled by another project, or a user
   instruction as independent vendor permission.
4. Generate and verify a fork-specific payload manifest and safe launcher/update
   policy. Exclude test data, lock files, logs and credentials; do not reuse the
   upstream-signed update manifest/channel as if it described this fork.
5. Rebuild and test the final exact stage, prepare corresponding-source offer,
   record known pacing/test limitations, then request separate authorization
   before creating a GitHub Release.

## Work in progress after the initial audit

The fork player now explicitly disables the upstream update checker and refuses
resuming previously staged portable updates. The fork launcher is compiled with
`VEYRA_FORK_NO_UPDATER`: it does not invoke upstream cleanup, apply updates, or
activate rollback/legacy version directories. Tests with an inert child verify
normal launch and rejected update-exit handling while retaining staged and extra
files. A trial stage with this launcher starts the player through the launcher.
The updater tests pass on this local build. These changes are not in the original
tested commit and require an exact source snapshot and final-package tests.

A separate **unreleased experimental stage** substitutes all six FFmpeg DLLs
from the verified 2.2.5 donor into a player built against 9.0.1 headers. The
normal direct imports have matching names, but that does not prove binary or
behavioral compatibility. Its initial startup smoke test returned exit code 1
because the experimental stage removed the launcher while retaining portable
markers: the player attempts to start the missing launcher before logging.
In a separate diagnostic copy, bypassing the launcher with `--managed-portable`
allowed the trial player with donor DLLs to reach QML and exit normally. A new
trial using the fork launcher also opened an ASCII-path H.264 test file and logged
its first hardware-decoded frame. This does not validate MF, FFmpeg ABI, all
codecs/filters or a final release; the stage remains unsuitable for distribution.
A non-ASCII media path passed on the command line failed with
`avformat_open_input` error -22 in both FFmpeg builds. Root cause: startup file
opening used Qt's argument list, which contained literal `?` characters in place of
unmappable characters (logged wide path `...\??.mp4`); FFmpeg itself opened the
same UTF-8 path correctly in an isolated test. Startup open and protocol parsing
now use the wide Windows command line. A local acceptance script (`tests/unit/
test_unicode_open_path.py`) passes for ASCII, Chinese directory, Chinese file and
both. Drag/drop, file dialogs and other non-startup entry points were not retested.
The original candidate remains unchanged.

`scripts/fork-package-inventory.py` can create and verify a complete
SHA-256/size list for a clean stage. Its output is unsigned, explicitly
`releaseReady: false`, and is neither an updater manifest nor proof of rights.
It is not yet integrated with a production launcher or release pipeline.

## Release approach (2026-12-09)

Because redistribution rights for upstream/NVIDIA/third-party runtimes are not
established for this fork, the first release is an **overlay** (`scripts/release/`):
only ten fork-built files (player, launcher, eight QML files) plus notices, a
SHA-256 manifest and an apply script. Users supply the official 2.2.5 NVIDIA ZIP, whose
hash is verified. Applying it to the donor ZIP was tested: all other 1,916 donor
files remain byte-identical; Veyra.exe starts the player; the H.264 sample opened with
ASCII and Chinese paths; no update checks were logged. The overlay was built from
source commit `8eda1a69`; later commits add release scripts/documents only.
Remaining unverified: MF on real hardware with this exact overlay, other codecs,
other GPUs, and the licensing of upstream components (unchanged, user-supplied).
