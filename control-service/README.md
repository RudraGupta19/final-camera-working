# Control Service (CV40 ecurl recorder)

- Build: `go build -o control-service.exe .`
- Run: `./control-service.exe --config ./config.json`
- Test recording (PowerShell): `powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File ./test_record.ps1`
- Test recording (CMD): `test_record.cmd`

Outputs:
- `C:\ProgramData\Enciris\Sessions\<sessionId>\video\` → MP4 + `recording_manifest.json`
- `C:\ProgramData\Enciris\Sessions\_latest\events.jsonl` → ecurl transcripts and events

Notes:
- Graceful stop uses CTRL+BREAK; running as Windows service may fall back to `taskkill`.
- OSD attaches canvas only; video routing remains unchanged.

