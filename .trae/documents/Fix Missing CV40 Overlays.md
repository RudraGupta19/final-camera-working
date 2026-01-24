## What’s Broken (Core Issue)
- The repo targets CV40 API 1.3.0 (see [cv40api_1.3.0.html](file:///c:/Users/Enciris/Desktop/finalcamerabuild/cv40api_1.3.0.html#L4094-L4169)), where HDMI output uses `overlay` / `overlayMode` and does not define `osd`.
- The control-service overlay boot code still posts `osd=canvas/<id>` ([overlay.go](file:///c:/Users/Enciris/Desktop/finalcamerabuild/control-service/overlay.go#L64-L73)), so the canvas never gets applied to the output → overlays become invisible.
- Both overlay boot paths can also initialize a 0×0 canvas if HDMI reports `video.size=[0,0]`, which would make drawing “work” but not show anything.

## Fix
1. Update control-service overlay attach to use the current API:
   - Replace `osd` usage with `overlay` (and keep/set `overlayMode=performance`).
   - Update the probe struct to read `overlay` instead of `osd`.
2. Make overlay canvas sizing robust:
   - In control-service and Flutter `DirectEcurl.ensureBoot()`, treat missing/zero size as a fallback (e.g. 3840×2160) before calling `canvas/<id>/init`.
3. Make boot failures visible (so this can’t silently regress again):
   - Return failure if overlay attach/init fails (instead of always succeeding), and log a clear event.

## Verification
1. Run control-service and hit `POST /api/app/boot`.
2. Verify `GET cv40:/0/hdmi-out/0` returns `overlay: "canvas/0"` (and `overlayMode` as expected).
3. Trigger an overlay draw (e.g., REC toast / slider toast) and confirm it appears on the HDMI output.

## Files I Will Change
- [control-service/overlay.go](file:///c:/Users/Enciris/Desktop/finalcamerabuild/control-service/overlay.go)
- [lib/services/ecurl_direct.dart](file:///c:/Users/Enciris/Desktop/finalcamerabuild/lib/services/ecurl_direct.dart)

If you confirm, I’ll apply these edits and re-run the boot + overlay checks.