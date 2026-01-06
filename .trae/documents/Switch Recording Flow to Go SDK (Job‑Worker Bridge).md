## Overview
- Build a small local Go HTTP service that uses lt/client/go to create and control CV40 job workers, returning reliable job URLs.
- Update Flutter to call this service instead of invoking ecurl, strictly following the job‑worker model: create → redirect jobUrl → /start|/pause|/start|/stop → poll GET until status==completed.

## Go Service Design
- Language/SDK: Go 1.25+, lt/client/go (using your existing local SDK via go.mod replace).
- Bind: http://127.0.0.1:8083 (can reuse your ControlApi base).
- Responsibilities:
  - Create Video File/Data workers with minimal payloads.
  - Start, pause, stop job workers.
  - Return Worker state (status, location, name, duration, size, packets).

## HTTP API
- POST /workers/file
  - body: { media: "video/mp4", location: "C:\\ProgramData\\Enciris\\Videos" }
  - returns: { jobUrl: "cv40:/client/jobs/..." }
- POST /workers/data (optional)
  - body: { media: "video/nv12", source?: "canvas/0" }
  - returns: { jobUrl: "cv40:/client/jobs/..." }
- POST /jobs/start
  - body: { jobUrl }
  - returns: { ok: true }
- POST /jobs/pause
  - body: { jobUrl }
  - returns: { ok: true }
- POST /jobs/stop
  - body: { jobUrl }
  - returns: { ok: true }
- GET /jobs/state
  - query: jobUrl
  - returns: Worker JSON: { status, location, name, duration, size, packets }

## Go Implementation Notes
- Create worker (file/data):
  - Minimal payload only (e.g., media + location for file; media (+ optional source) for data).
  - Expect lt.ErrRedirect; derive jobUrl via lt.RedirectLocation(err).
- Control:
  - client.Post(jobUrl+"/start|pause|stop", nil, nil).
  - client.Get(jobUrl, &worker) for polling until status==completed.
- Logging: log jobUrl, start/pause/stop success, final path.

## Flutter Integration
- Replace DirectEcurl recording methods with HTTP calls to the bridge:
  - startRecording → POST /workers/file, then POST /jobs/start; show REC only after start ok.
  - pauseRecording/resumeRecording → POST /jobs/pause / POST /jobs/start; update lane text.
  - stopRecordingAndGetPath → POST /jobs/stop; poll GET /jobs/state until completed; return join(location,name).
- Remove direct‑mode branches and ecurl invocations in recording path.

## Configuration
- Bridge URL: http://127.0.0.1:8083 (align with ControlApi base or add a new one).
- Ensure go.mod replace: lt/client/go => your local SDK path.

## Verification
- Start → receive jobUrl and "start ok"; REC visible.
- Pause/Resume → ok responses; lane text toggles.
- Stop → completed status; final path is playable and non‑zero duration.
- Optional: Create a Data Worker via /workers/data to confirm redirect behavior on your firmware.

## Outcome
- Consistent job URLs and reliable stop/completion across firmware builds; finalized MP4s with correct durations; UI stays in sync with worker state.