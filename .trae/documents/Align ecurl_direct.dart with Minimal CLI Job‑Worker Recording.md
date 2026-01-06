## Changes to Implement
1. Remove legacy process recording
- Delete or rename start()/stop() that run `ecurl rec ...` [ecurl_direct.dart:L43-L75].
- Ensure UI calls startRecording/pause/resume/stopRecordingAndGetPath only.

2. Enforce redirect job‑worker in startRecording
- Keep minimal create (media=video/mp4, location=dir) and raw redirect detection [L715-L738].
- Remove direct‑mode fallback block [L739-L753]; require jobUrl to exist and start only via `$jobUrl/start`.
- Show REC only after `$jobUrl/start` succeeds [L755-L761].
- Do not draw failure toasts here; return false and let UI handle messaging.

3. Tighten redirect regex
- Replace `_extractJobUrlFromRaw` with exact pattern: `RegExp(r'cv40:/client/jobs/[^\s\"\'\}]+')` [L950-L955].

4. Unify stop flow on job‑worker
- Remove direct branch in `stopRecordingAndGetPath()` [L765-L788].
- Always POST `$jobUrl/stop`, then poll GET until `_extractFinalPath(...)` returns a path [L789-L821].
- Remove lane2 failure toast in stop path [L814-L816]; let UI own toasts.

5. Pause/Resume
- Keep as is: `$jobUrl/pause` and `$jobUrl/start` [L825-L839], and sync `_recPaused`.

6. Photo capture fix
- Change `capturePhotoJpeg()` to create with `media=image/jpeg` and minimal keys only [L603-L612], removing the initial `video/mp4` attempt.
- Poll worker URL until completed; return final path [L634-L647].

7. Boot/overlay
- Keep `ensureBoot()` with optional OSD as already implemented [L80-L97].
- Show/hide REC in start/stop at the correct moments.

## Verification
- Add prints already present: jobUrl, start ok, stop completed, final path.
- Run recording; confirm unlimited duration (no duration key sent).
- Confirm final path returns only after completed and file is playable.

## Outcome
- Single, robust recording path identical to CLI: minimal create → redirect → start/pause/start/stop → poll until completed → finalized filepath. UI stays in sync; no one‑frame outputs; unlimited until stop.