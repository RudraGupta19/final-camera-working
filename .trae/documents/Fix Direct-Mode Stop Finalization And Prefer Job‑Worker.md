## Goals
- Ensure stop targets the actual recording worker and waits until the MP4 is finalized (non‑zero duration)
- Prefer job‑worker mode when available; fall back to direct mode cleanly when firmware returns direct JSON

## Preferred Path: Job‑Worker Mode
- Create with minimal payload (media=video/mp4, location)
- Capture raw output and extract cv40:/client/jobs/... via regex
- Start via POST jobUrl/start; pause/resume via POST jobUrl/pause and POST jobUrl/start
- Stop via POST jobUrl/stop; poll GET jobUrl until status==completed; return location+name

## Direct Mode: Robust Stop Strategy
1. Stop endpoint probing (sequential fallbacks)
- Try POST cv40:/0/camera/0/file/stop (path endpoint)
- If no completion, try POST cv40:/0/camera/0/file with -d op=stop
- If still no completion, try POST cv40:/0/camera/0/file with -d action=stop
- For each attempt, capture exitCode/stdout/stderr once to identify which variant the firmware accepts

2. Polling until finalized
- After a stop variant succeeds, poll GET cv40:/0/camera/0/file every 250ms up to 60s
- Break when status ∈ {completed, stopped, idle}
- Then wait for file stability: size unchanged for 3 cycles @ 250ms

3. Guardrails
- Prevent double-starts while a previous direct recording is still running
- Do not return the path on timeout; only return once completion is observed or fail explicitly

## Instrumentation
- Log which stop variant was accepted (based on stderr/stdout or status change)
- Log the status transitions and final path

## Acceptance Criteria
- For redirect builds: stop returns a finalized, playable mp4 (jobUrl/stop → completed)
- For direct JSON builds: stop via the correct variant finishes within the extended timeout and the mp4 shows a non‑zero duration

## Next Steps
- Implement stop probing and extended polling in ecurl_direct.dart
- Keep job‑worker path unchanged and preferred; maintain minimal payload and raw redirect detection
- Verify with a full start→stop cycle and confirm duration is non‑zero