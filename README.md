# AMD Camera Frontend — Job‑Worker Bridge Recording

This app records video using the CV40 Job‑Worker model via a local Go bridge. The bridge wraps the `lt/client/go` SDK to reliably create a Video File Worker, obtain the `cv40:/client/jobs/...` URL by redirect, and control recording with start/pause/resume/stop. The Flutter app talks only to the bridge HTTP API, ensuring finalized non‑zero duration MP4 files.

## Overview
- Local Go HTTP bridge exposes endpoints for worker creation and job control.
- Flutter service uses the bridge to start/pause/resume/stop and to poll job state until completion.
- Recording is strictly job‑worker only to guarantee reliable redirect to a job URL and proper finalization.

## Bridge Service
- Location: [tools/worker_bridge/main.go](file:///c:/Users/Enciris/Desktop/frontend-amd-camera-main/tools/worker_bridge/main.go)
- Module: [tools/worker_bridge/go.mod](file:///c:/Users/Enciris/Desktop/frontend-amd-camera-main/tools/worker_bridge/go.mod)
- Listens on: `http://127.0.0.1:8083/`
- Dependencies: Go 1.25, CV40 Go SDK at `C:/Users/Enciris/Documents/cv40sdk_1.2.1/go` (via `replace`)

### Endpoints
- POST `/workers/file` → create Video File Worker  
  Request JSON: `{ "media": "video/mp4", "location": "C:\\path\\to\\dir" }`  
  Response JSON: `{ "jobUrl": "cv40:/client/jobs/..." }`
- POST `/workers/data` → create Video Data Worker (optional)  
  Request JSON: `{ "media": "video/nv12", "source"?: "...", "size"?: [w,h], "framerate"?: number }`  
  Response JSON: `{ "jobUrl": "cv40:/client/jobs/..." }`
- POST `/jobs/start` → start job  
  Request JSON: `{ "jobUrl": "cv40:/client/jobs/..." }`
- POST `/jobs/pause` → pause job  
  Request JSON: `{ "jobUrl": "cv40:/client/jobs/..." }`
- POST `/jobs/stop` → stop job  
  Request JSON: `{ "jobUrl": "cv40:/client/jobs/..." }`
- GET `/jobs/state?jobUrl=<encoded>` → get job/worker state  
  Response JSON: CV40 Worker object (includes `status`, `name`, `location`, `length`, etc.). Poll until `status == "completed"`.

### Start the Bridge

```bash
cd tools/worker_bridge
go mod tidy
go run .
```

Quick test with curl:

```bash
curl.exe -s -X POST ^
  -H "Content-Type: application/json" ^
  -d "{\"media\":\"video/mp4\",\"location\":\"C:\\\\Users\\\\Enciris\\\\Videos\\\\bridge_test\"}" ^
  http://127.0.0.1:8083/workers/file
```

Expected response:

```json
{ "jobUrl": "cv40:/client/jobs/..." }
```

## Recording Flow in Flutter
- Service: [lib/services/ecurl_direct.dart](file:///c:/Users/Enciris/Desktop/frontend-amd-camera-main/lib/services/ecurl_direct.dart)
- Base URL: `http://127.0.0.1:8083` (see `bridgeBaseUrl`)

### Steps
1. Create Video File Worker:
   - POST `/workers/file` with `{ media: "video/mp4", location: "<dir>" }`
   - Capture `jobUrl` from the JSON response.
2. Start recording:
   - POST `/jobs/start` with `{ jobUrl }`
3. Pause/resume:
   - POST `/jobs/pause` or `/jobs/start` with `{ jobUrl }`
4. Stop recording:
   - POST `/jobs/stop` with `{ jobUrl }`
5. Finalize and get file path:
   - Poll `/jobs/state?jobUrl=...` until `status == "completed"`
   - The finalized file is typically `path = join(location, name)` from the worker state.

### Key Methods
- `startRecording({required String localDir})`  
  Creates a worker via the bridge and starts the job.
- `pauseRecording()` / `resumeRecording()`  
  Controls the job via bridge endpoints.
- `stopRecordingAndGetPath()`  
  Sends `stop`, polls job state until completed, then returns the finalized file path.

## Run the App (Windows)

```bash
flutter devices
flutter run -d windows -v
```

Requirements:
- Visual Studio 2022 with Desktop C++ workload (for Windows builds).
- `flutter config --enable-windows-desktop` if desktop isn’t enabled.

## Architecture Notes
- The bridge wraps `lt/client/go` so we don’t rely on stdout parsing or curl redirect behavior.
- Worker creation intentionally uses minimal payloads to trigger SDK redirect → job URL.
- All UI recording controls route through the job URL for reliability across firmware versions.

## Troubleshooting
- 400 on `/workers/file`:
  - Ensure CV40 SDK and device are available.
  - Verify `location` exists and is writable.
  - Confirm `replace lt/client/go` path in `go.mod` points to the SDK.
- No job URL returned:
  - Check the bridge console logs.
  - Verify the device connection and that the SDK supports the worker type.
- App not launching on Windows:
  - Use `flutter run -d windows -v`.
  - Run `flutter doctor -v` to confirm toolchain.

## Code References
- Bridge server: [main.go](file:///c:/Users/Enciris/Desktop/frontend-amd-camera-main/tools/worker_bridge/main.go)
- Bridge module: [go.mod](file:///c:/Users/Enciris/Desktop/frontend-amd-camera-main/tools/worker_bridge/go.mod)
- Flutter recording service: [ecurl_direct.dart](file:///c:/Users/Enciris/Desktop/frontend-amd-camera-main/lib/services/ecurl_direct.dart)
