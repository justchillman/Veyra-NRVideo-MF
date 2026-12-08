# Media Foundation prototype provenance

The unintegrated `MfCaptureVideo.cpp`, `MfCaptureVideo.h`, and `MfCaptureBuffer.h` prototype files were copied unchanged from the local `PushFPS-4.6.0-MF-Release-Source` snapshot. That snapshot identifies [DosukaSOL/PushFPS](https://github.com/DosukaSOL/PushFPS) and contains a GPL-3.0 license. The exact upstream commit and authorship of the local Media Foundation changes have not been established; verify them before distribution.

The local source archive `PushFPS-4.6.0-MF-Release-Source-Backup.zip` has SHA-256 `7a8a11668f50c462ddc4d5882682a7cee248b2bb29bba502249664a3e3bc6b21`. Its corresponding files and the initial copies have these SHA-256 values:

- `src/source/MfCaptureVideo.cpp`: `428d5d756695d9a3777399957e33cd96c31bf1c3e08e631248c8410860378c6d`
- `include/veyra/source/MfCaptureVideo.h`: `8bb0459370bdd71a7443b9cdbe917de95eeddac4bf223a51cddcc987c5e4450e`
- `include/veyra/source/MfCaptureBuffer.h`: `36f1d9452b113b742d41643b754ba5bd38c700e3bac1be5872fc265d82c45ab3`

The prototype has since been adapted and connected to the capture UI and engine. Its changes must be reviewed and validated on real hardware before release. New capture selections default to Media Foundation. An existing saved DirectShow format key remains associated with DirectShow, because the old and new backends have different format identities; switching backend requires a supported selection and never silently falls back. Blackmagic native capture keeps its native source.

Raw and decoded format negotiation, separate DirectShow audio, hardware-specific controls, interlaced modes, HDR, device recovery, and feature compatibility remain subject to hardware testing. The source reader enumerates progressive and two-field interleaved modes; single-field and mixed modes are not yet supported. Media Foundation and DirectShow may expose different modes for a device. Device selection first requires an exact interface match, then permits a unique match of the full USB or PCI PnP instance when only the interface-class GUID differs; ambiguous matches are rejected. A mismatched identifier is not replaced by an unrelated device with the same name.

MJPEG, H.264 and HEVC Media Foundation modes use native compressed samples and a P010 software decoder. Offline integration tests cover queue/decoder/packet behavior with MJPEG and synthetic 10-bit H.264/HEVC, including length-prefixed packets, HDR VUI, packet overflow and keyframe recovery. Formats deeper than 10 bits are rejected; other compressed subtypes remain disabled. These tests do not exercise a physical MF source, its sequence-header representation, the GPU graph, audio or display. DirectShow's existing compressed behavior is unchanged.

The enabled subtype GUIDs are `MJPG`, `H264` and `HEVC`. The `h264`, `X264`, `avc1`, `hevc` and `H265` aliases, and `AV01` and `VP90`, remain disabled because their MF-native subtype negotiation and packet framing have not been independently exercised. The H.264 and HEVC injection tests used both Annex B and MP4 length-prefixed packets with their codec configuration records; that does not establish what a particular capture driver supplies.
