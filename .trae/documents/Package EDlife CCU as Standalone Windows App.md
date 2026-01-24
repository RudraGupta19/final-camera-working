## Best Way (Windows 10 Pro)
- You **do not need MSIX/installer packaging** to do kiosk mode. The most reliable path on Pro is:
  - Build the app + services on your dev machine
  - Copy a **deployment folder** to a fixed path on the kiosk PC (e.g., `C:\App\EDlifeCCU\`)
  - Configure **autologon** + **shell replacement** to launch a watchdog that runs your stack

This keeps things simple, repeatable, and “appliance-like”, without involving Windows Store/MSIX constraints.

## “Will I lose my code/files/data?”
- Your **source code** (this repo) is not touched by kiosk configuration. Kiosk steps change **Windows settings on the target machine**.
- Risk is mainly **device data** (recordings/logs) if the OS is reset/reimaged or disk corruption happens.
  - For safety on Windows 10 Pro: keep recordings on a separate partition (e.g., `D:\`) or rely on USB copy (you already do).  
  - Avoid “debloater” scripts unless you have a known-good, reversible set.

## What You Already Have
- A kiosk roadmap already exists: [kiosk.md](file:///c:/Users/Enciris/Desktop/finalcamerabuild/kiosk.md#L25-L200)
- A stack supervisor script exists: [start_all.ps1](file:///c:/Users/Enciris/Desktop/finalcamerabuild/start_all.ps1)

## Key Improvement Needed (So it’s truly ‘appliance’)
Right now `start_all.ps1` is dev-oriented (it checks for Go/Flutter and builds). A kiosk machine should run **prebuilt binaries** with **no toolchains installed**.

## Optimal Workflow (Dev → Deploy → Test Both Modes)
### A) On your dev machine (daily workflow)
1. Build everything:
   - `flutter build windows --release`
   - `go build` for `tools\worker_bridge`
   - `go build` for `control-service`
2. Create a single deployment folder (example layout):
   - `app\` = Flutter Release bundle folder (exe + dlls + data)
   - `services\worker_bridge.exe`
   - `services\control-service.exe` + `config.json`
   - `start_all.ps1` / `stop_all.ps1`
3. Smoke test locally by running the deployment folder from a different path.

### B) On the kiosk PC (repeatable deploy)
1. Copy the deployment folder to `C:\App\EDlifeCCU\`.
2. Test in normal Windows mode first (Explorer still running): run the supervisor to confirm ports/services.
3. Enable kiosk shell only after the stack is proven stable.

### C) Kiosk mode (Windows 10 Pro)
- Use **Autologon** (Sysinternals) for the kiosk user.
- Use **Shell replacement** (HKCU Winlogon Shell) for that kiosk user.
- Use a **watchdog loop** so if the app crashes, it restarts automatically.

## Service Mode (Backdoor) – Best Practice
- Implement a hidden trigger in Flutter (e.g., 5 taps on logo in 1s) → PIN dialog.
- After PIN success:
  - **Temporary service mode**: `Process.start('explorer.exe', [])` to bring desktop/taskbar.
  - Add a button “Exit Service Mode” that kills explorer (optional) and returns to the app.
  - Optionally show device diagnostics (service status, ports 8083/8084) so technicians can verify quickly.
- For **full restore** (if you ever need to permanently undo kiosk): app can run `reg.exe` to set Shell back to `explorer.exe` and then log off.

## Proposed Implementation Plan (in this repo)
## 1) Make start_all.ps1 kiosk-friendly
- Add a `-NoBuild` mode:
  - Skip `go build` and `flutter build`
  - Do not require Go/Flutter presence
  - Run only prebuilt `worker_bridge.exe`, `control-service.exe`, and the app exe.
- Add a `-Watchdog` mode:
  - Infinite loop restarting the app if it exits
  - Keep services running and ensure ports are open before launching app

## 2) Add Service Mode UI to Flutter
- Add hidden tap trigger + PIN dialog.
- After correct PIN:
  - Launch `explorer.exe` (temporary service mode)
  - Provide “Restore Kiosk” action (sets Shell back to watchdog and logs off/restarts)

## 3) Add a “Kiosk Toggle” helper (minimal, reversible)
- Provide two commands (either inside the app service menu, or via a small PowerShell snippet):
  - Enable kiosk shell: set HKCU Shell to watchdog command
  - Disable kiosk shell: set HKCU Shell to `explorer.exe`

## 4) Verification (covers your requirement: test last build + all services)
- Build Release artifacts.
- Run from deployment folder (normal mode): verify bridge/control ports and a record/copy cycle.
- Enable kiosk shell for kiosk user and reboot:
  - Confirm autologon → app-only UI
  - Confirm services start before UI
  - Confirm service-mode PIN opens explorer and returns.

If you accept this plan, I’ll implement the `start_all.ps1` kiosk switches first (NoBuild + Watchdog), then add the Flutter “Service Mode” gesture/PIN + actions, and finally provide the exact registry/scheduled-task commands using your chosen install path.