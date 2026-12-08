# Media Foundation prototype provenance

The unintegrated `MfCaptureVideo.cpp`, `MfCaptureVideo.h`, and `MfCaptureBuffer.h` prototype files were copied unchanged from the local `PushFPS-4.6.0-MF-Release-Source` snapshot. That snapshot identifies [DosukaSOL/PushFPS](https://github.com/DosukaSOL/PushFPS) and contains a GPL-3.0 license. The exact upstream commit and authorship of the local Media Foundation changes have not been established; verify them before distribution.

The local source archive `PushFPS-4.6.0-MF-Release-Source-Backup.zip` has SHA-256 `7a8a11668f50c462ddc4d5882682a7cee248b2bb29bba502249664a3e3bc6b21`. Its corresponding files and the initial copies have these SHA-256 values:

- `src/source/MfCaptureVideo.cpp`: `428d5d756695d9a3777399957e33cd96c31bf1c3e08e631248c8410860378c6d`
- `include/veyra/source/MfCaptureVideo.h`: `8bb0459370bdd71a7443b9cdbe917de95eeddac4bf223a51cddcc987c5e4450e`
- `include/veyra/source/MfCaptureBuffer.h`: `36f1d9452b113b742d41643b754ba5bd38c700e3bac1be5872fc265d82c45ab3`

## Additional local history (2026-12-08 audit)

The local Codex session `01a243ad-52e5-7542-8e3f-ea612a85289b` records the user requesting an MF NV12 path in PushFPS 4.5.9 and a subsequent tool call on 2026-12-05 writing `MfCaptureVideo.h` and `MfCaptureVideo.cpp` into that local tree. The session discusses Nitlink's approach and existing PushFPS Media Foundation device-opening code as technical context; the log alone does not establish that every part of the implementation is independent of all third-party code. A later local Codex session `01a247cf-aa40-7630-a6b6-a683cd11c16a` records adding `MfCaptureBuffer.h` to the local PushFPS 4.6.0 tree on 2026-12-05 UTC. The exact evolution and rights of all contributions remain to be reviewed.

The official PushFPS tag `v4.6.0` resolves to `4439f630b0570a5280cd1dd33691e8bdb605c806`. Inspection of that tag's Git tree did not find these three `MfCapture*` files. Therefore, the local MF-modified snapshot must not be presented as unmodified official PushFPS 4.6.0 or attributed to its contributors without further evidence. The official project's `LICENSE` and `NOTICE.md` state GPL-3.0 and identify DosukaSOL and PushFPS contributors for their work; this does not by itself settle authorship or rights for the local additions. Preserve the local archive and session evidence, review its full source lineage and any copied third-party material, and confirm the intended distribution terms before publishing binaries.

## Integration and validation limits

The prototype has since been adapted and connected to the capture UI and engine. The user reports successful real-hardware picture, colour and audio with NV12, YUY2, RGB24 and MJPEG at 1080p60; this is not a colour-reference or systematic A/V-sync measurement. Additional release review and hardware-specific validation remain necessary. New capture selections default to Media Foundation. An existing saved DirectShow format key remains associated with DirectShow, because the old and new backends have different format identities; switching backend requires a supported selection and never silently falls back. Blackmagic native capture keeps its native source.

Raw and decoded format negotiation, separate DirectShow audio, hardware-specific controls, interlaced modes, HDR, device recovery, and feature compatibility remain subject to hardware testing. The source reader enumerates progressive and two-field interleaved modes; single-field and mixed modes are not yet supported. Media Foundation and DirectShow may expose different modes for a device. Device selection first requires an exact interface match, then permits a unique match of the full USB or PCI PnP instance when only the interface-class GUID differs; ambiguous matches are rejected. A mismatched identifier is not replaced by an unrelated device with the same name.

MJPEG, H.264 and HEVC Media Foundation modes use native compressed samples and a P010 software decoder. Offline integration tests cover queue/decoder/packet behavior with MJPEG and synthetic 10-bit H.264/HEVC, including length-prefixed packets, HDR VUI, packet overflow and keyframe recovery. Formats deeper than 10 bits are rejected; other compressed subtypes remain disabled. These tests do not exercise a physical MF source, its sequence-header representation, the GPU graph, audio or display. DirectShow's existing compressed behavior is unchanged.

The enabled subtype GUIDs are `MJPG`, `H264` and `HEVC`. The `h264`, `X264`, `avc1`, `hevc` and `H265` aliases, and `AV01` and `VP90`, remain disabled because their MF-native subtype negotiation and packet framing have not been independently exercised. The H.264 and HEVC injection tests used both Annex B and MP4 length-prefixed packets with their codec configuration records; that does not establish what a particular capture driver supplies.

## Third-party reference review (2026-12-09)

The same Codex session shallow-cloned `nitlink-dev/nitlink` (commit `dc5178df82548487eee46efded4acb8f71b43fc7`, MIT) to inspect its capture approach, and searched its capture sources for Media Foundation/format handling. A normalized line comparison (non-trivial lines of at least 35 characters; includes/comments excluded) of the three `MfCapture*` files against NitLink C/C++ sources outside `third_party` found 3 shared generic Media Foundation API lines in `MfCaptureVideo.cpp` and none in the two headers (`MfCaptureBuffer.h`, `MfCaptureVideo.h`). This does not exclude conceptual influence, but no copied implementation was found; NitLink is credited as a reference. The maintainer who commissioned and integrated the code is the fork author, and the fork is distributed under GPL-3.0-only. This is an engineering review, not legal advice.
