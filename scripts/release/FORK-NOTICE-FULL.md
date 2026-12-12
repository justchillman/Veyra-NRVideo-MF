# Veyra-NRVideo-MF fork notice (full portable package)

This is an **unofficial fork** of [Likely7/Veyra-NRVideo](https://github.com/Likely7/Veyra-NRVideo)
2.2.5 (NVIDIA portable package), GPL-3.0-only like upstream (`LICENSE`, `NOTICE.md`). Not
endorsed by the upstream author.

## Contents and licences
Apart from the files listed in `OVERLAY-MANIFEST.json` (fork player, launcher, QML,
shaders and notices) and the package notices/inventory, the payload is carried over
from the official upstream 2.2.5 NVIDIA ZIP
(SHA-256 `33570e6958582fc73304f470ec5e0d1b88c1d7225cb042a5ee521b286eca5e4e`).
Upstream and third-party runtimes (NVIDIA, Microsoft DirectML/ONNX, Qt, FFmpeg, libdovi,
Moonlight and others) are redistributed unchanged under their own licences, which remain
in `app/licenses/`. This fork has **not independently audited** those redistribution rights;
they follow the upstream package. If you are a rights holder with a concern, open an issue
and the affected files will be removed.

## Fork changes
- Media Foundation capture backend (NV12, YUY2, RGB24, MJPEG; MJPEG/H.264/HEVC compressed
  paths), SDR transfer choices, MJPEG/VFG scheduling fix.
- PS5/PS4 Remote Play and Xbox streaming are not built.
- Upstream in-app update/launcher cleanup disabled; update manually from this repository.
- Fix: non-ASCII media paths opened from the command line.
- Preview scaling: 16 filters with independent strength, including Anime4K CNN and retro filters.
  See `app/docs/PRESENTATION_SCALING_FILTERS.md` and `app/THIRD_PARTY_NOTICES.md`.

## Known limits
- Maintainer tested on one LCC5046B card at 1080p60 (the four formats) with an earlier
  build; this exact package was not run on capture hardware. No latency/CPU improvement
  is claimed. HDR, interlaced, other cards/GPUs untested.
- Built against FFmpeg 9.0.1 headers; runs with upstream's 9.0.2 runtime (basic playback verified).

Provenance of the MF code: `docs/MF_PROTOTYPE_PROVENANCE.md` in the source.
Corresponding source: this repository at the tag recorded in `OVERLAY-MANIFEST.json` (and its descendants).
Upstream corresponding source: https://github.com/Likely7/Veyra-NRVideo/releases/tag/v2.2.5-sources
