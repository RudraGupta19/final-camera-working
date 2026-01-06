## Fix Go Dependencies
- Open PowerShell and go to tools/worker_bridge
- Run:
  1) go get github.com/tarm/serial
  2) go get golang.org/x/sys/windows
  3) go get golang.org/x/term
  4) go mod tidy
- Ensure go.mod still has: replace lt/client/go => C:/Users/Enciris/Documents/cv40sdk_1.2.1/go

## Start The Bridge
- From tools/worker_bridge: go run .
- The server should bind at http://127.0.0.1:8083
- Optional quick check:
  - curl -X POST http://127.0.0.1:8083/workers/file -H "content-type: application/json" -d '{"media":"video/mp4","location":"C:\\ProgramData\\Enciris\\Videos"}'
  - Expect: {"jobUrl":"cv40:/client/jobs/..."}

## Run The Flutter App
- In the project root: flutter run -d windows
- Use the Start button:
  - Start sends POST /workers/file → receives jobUrl
  - Then POST /jobs/start → recording begins, REC overlay shown
- Pause/Resume send /jobs/pause and /jobs/start
- Stop sends /jobs/stop and polls /jobs/state until status==completed
- Final path returned is location+name; Windows shows a non‑zero duration

## Notes
- If the bridge doesn’t start, re-check SDK path and firewall for port 8083
- If jobUrl is still missing, test /workers/data to confirm redirect behavior
- Keep the bridge running while testing the app