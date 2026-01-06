## Goals
- Start, pause/resume, stop reliably on firmware that returns either a redirect job URL or a direct JSON payload
- Always return a finalized, playable file path and keep overlays in sync

## What JSON Provides
- Direct file worker JSON: status="running", location, name → sufficient to start and know output path immediately
- Job-worker redirect: some tools emit {error:"redirect", location:"cv40:/client/jobs/..."} in JSON; others only write the redirect to raw stdout/stderr
- Conclusion: JSON alone is not always enough to discover the job URL; capture raw output and regex-scan for cv40:/client/jobs/...

## Start Strategy
1. Create minimal worker
- POST cv40:/0/camera/0/file with: media=video/mp4, location=<dir>
- Do not send extra keys; omit duration for unlimited
2. Capture raw output
- Collect exitCode, stdout, stderr; combined string
- Regex: cv40:/client/jobs/[^\s"'\}]+ → jobUrl
3. Decide mode
- If jobUrl exists: job mode
  - POST jobUrl/start
  - On success, show REC and set _recordWorkerUrl=jobUrl, _recPaused=false
- Else if JSON shows status=="running" and has location+name: direct mode
  - Set _directRecUrl='cv40:/0/camera/0/file'
  - Set _directRecPath=join(location,name)
  - Set _recordWorkerUrl='direct', _recPaused=false
  - Show REC
- Else: return false

## Pause/Resume Strategy
- Job mode: POST jobUrl/pause and POST jobUrl/start; update _recPaused accordingly
- Direct mode: unsupported; return false (UI already guards and updates lane only on success)

## Stop Strategy
- Job mode:
  - POST jobUrl/stop
  - Poll GET jobUrl (follow any {error:"redirect", location} hops) until status==completed
  - Extract final path from location+name and return; hide REC and clear state
- Direct mode:
  - POST _directRecUrl with op=stop and media=video/mp4
  - Poll GET _directRecUrl until status in {completed, stopped, idle}
  - Wait for file stability (size unchanged for 3 cycles @ 250ms)
  - Return _directRecPath; hide REC and clear state

## Polling & Finalization
- Poll every 200–250ms with deadline ~20s
- Path extraction: prefer location+name when status==completed; fall back to fields like file/path when present and look like absolute paths

## Overlay & UX Sync
- Show REC only after jobUrl/start succeeds, or immediately in direct mode
- Hide REC when stop completes
- Let UI own toasts for start failure (service returns false)

## Logging
- Print: create rc, raw, jobUrl, start ok, direct path, stop sent, completed path

## Outcome
- Works on both firmware variants: redirect job-workers and direct JSON file workers
- Always returns finalized playable path and keeps UI overlays correct