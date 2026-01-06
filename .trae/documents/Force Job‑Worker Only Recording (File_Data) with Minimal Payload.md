## Objectives
- Drop direct mode entirely; require a cv40:/client/jobs/... redirect before starting
- Send the exact minimal requests defined in the docs so firmware returns a job URL consistently
- Use job endpoints for start/pause/start/stop and poll GET until status==completed, then return location+name

## Requests To Send (Exact)
- Video File Worker (recording):
  - POST cv40:/0/camera/0/file
  - Body: media=video/mp4, location=<C:\ProgramData\Enciris\Videos>
  - No other keys (no source, no duration, no split*, no extra)
  - Expect: { error:"redirect", location:"cv40:/client/jobs/..." } or redirect text in raw stderr/stdout
- Video Data Worker (optional diagnostic):
  - POST cv40:/0/camera/0/data
  - Body: media=video/nv12 (optionally source=canvas/<id> or board input if required)
  - Expect: redirect with job URL

## Implementation Changes
- Enforce redirect‑only in startRecording:
  - Run the file create with the exact minimal payload
  - Capture stdout+stderr; regex‑scan for cv40:/client/jobs/...
  - Also parse JSON and accept only {error:"redirect"} with location starting with cv40:/client/jobs/
  - If no jobUrl → return false (do not start)
  - If jobUrl → POST jobUrl/start; on success set state, show REC
- Pause/Resume (job only):
  - pause → POST jobUrl/pause, set _recPaused=true
  - resume → POST jobUrl/start, set _recPaused=false
- Stop (job only):
  - POST jobUrl/stop
  - Poll GET jobUrl every 200–250ms until status==completed
  - Build final path from location+name and return; hide REC and clear state
- Remove/disable any direct‑mode branches and non‑job endpoint stop logic

## Robust Redirect Detection
- Keep top‑level runner capturing exitCode/stdout/stderr
- Regex: cv40:/client/jobs/[^\s"'\}]+ on combined output
- Accept JSON redirect only if location starts with cv40:/client/jobs/

## Error Handling & Logging
- Log create rc, raw output, extracted jobUrl, start ok, stop sent, completed path
- Return false (no UI toast from service) when jobUrl cannot be obtained

## Verification
- Start → expect a non‑empty jobUrl, start ok=true, REC shown
- Pause/resume → job endpoints succeed, lane text toggles
- Stop → completed observed; final path is playable and has non‑zero duration
- Optional: create a Data Worker to confirm environment consistently returns redirect

## Outcome
- Recording flow strictly follows the documented job‑worker model; only proceeds when firmware returns a job URL. This ensures stop/completion semantics are correct and files finalize properly.