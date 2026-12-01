# Score video export — deterministic 60 fps

Projects and export → Export video offers black-on-white or white-on-black,
the selected loop range or whole project, 1–32 repeats, and 720p, 1080p,
1440p or native UHD 3840×2160. All resolutions use 60 fps.

Each complete canvas image (background, notation and cursor) is encoded offline
at timestamp frameIndex / 60 with duration 1 / 60. The display refresh rate,
requestAnimationFrame, window visibility and elapsed encoding time do not drive
the media timeline. A slow encoder increases export time without dropping slots.
The final video may extend by less than one frame beyond its PCM track.

Frames use StaffPainter at the chosen pixel resolution. The cursor is evaluated
on the global frame timeline, including the opening grace pickup and all repeats.
Non-frame-aligned loop joins are not rounded separately. RhythmicPerformance
still supplies tempo/Triplet Feel timing; selection membership, sample overrides
and mixer behaviour remain the existing PatternAudio video path.

WebCodecs video AND audio encoders are required in a secure context. The app probes
the chosen size at 60 fps (VP9, then VP8) and Opus before expensive preparation.
Unsupported browsers receive an explicit message, without a lower-frame-rate
fallback. Capability probes are not a guarantee of available hardware resources;
runtime encoding failures are reported without saving partial output. Current
Chrome/Edge are suggested when the browser lacks the encoders. Zen/Firefox
capabilities depend on their version, OS and available codecs.

Mediabunny 1.66.5 is bundled locally and unmodified under MPL-2.0; see
web/vendor/README.md and mediabunny-LICENSE.txt for source and license information.
Its CanvasSource snapshots each frame and propagates encoding backpressure.
AudioSampleSource encodes the original PCM sample clock, interleaved with video
input. Its WebM muxer writes finite duration, nominal 60 fps and seek metadata.
Encoded frame count is checked against the expected count before download.
WebM stores block timestamps on its millisecond container timebase; the frame
schedule and nominal frame rate remain 60 fps without dropped/duplicated slots.

Cancellation disposes encoders and bitmaps. At most two decoded page bitmaps are
cached, including for 4K. Other limits remain 10 minutes, 64 measures and 512 MB
output. No microphone, screen capture, live audio context, remote service or CDN
is used. Existing video_webm.js is retained for its legacy tests but no longer
loaded by the app. The normal WAV/PDF/PNG and live transport paths are unchanged.

Validation:
- flutter test test/domain/video_export_test.dart test/widget/video_export_dialog_test.dart
- node --test tool/video_frames_test.cjs
- flutter analyze --no-pub
- Actual browser export and file decoding: verify resolution, frame count, nominal
  frame rate, timestamp sequence, whole cursor columns, audio and repeat joins.

Primary references:
https://developer.mozilla.org/en-US/docs/Web/API/VideoEncoder
https://developer.mozilla.org/en-US/docs/Web/API/WebCodecs_API/Using_the_WebCodecs_API
https://mediabunny.dev/guide/media-sources
https://mediabunny.dev/guide/writing-media-files

Release review, 2026-12-01: 8 relevant Flutter tests and 5 Node timeline/capability
tests passed, analyzer clean. Actual in-app Chromium exports were decoded with
FFmpeg: 3840×2160 VP9/Opus, two loops, 160/160 frames; 2560×1440, one loop,
80/80 frames; three pages over two loops, 960/960 frames. All advertise 60 fps;
block timestamp increments are 16/17 ms as expected for the WebM millisecond
timebase, with no gaps or duplicate frame slots. Sampled 4K frames 20–22 have
whole cursor columns at x864–869, 884–889, 904–909 across the entire cursor
height. Repeat frames 24 and 504 have identical cursor columns; compression-only
pixel differences have mean absolute error 0.020/255 and none greater than 20.
All four expected drum attacks are present in the two-loop audio. Cancelling an
active encoder, then exporting 1440p, succeeds without a partial download or
console error. Ten-minute stress, actual Zen/Firefox, and VP8 fallback were not
exercised. Served release and vendor bytes matched local output; vendor bytes
also matched the original package bundle.
