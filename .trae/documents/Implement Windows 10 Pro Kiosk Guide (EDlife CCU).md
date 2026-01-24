## What’s Already Implemented In This Repo
- `start_all.ps1` already supports the kiosk flags your guide uses: `-NoBuild`, `-Watchdog`, `-RunBinary`, `-ExeDir` (see [start_all.ps1](file:///c:/Users/Enciris/Desktop/finalcamerabuild/start_all.ps1#L1-L167)).
- The Flutter app already has the “5 taps → PIN 2580 → Service Mode menu” backdoor, plus:
  - Launch Explorer (temporary service)
  - Enable/Disable kiosk shell (sets HKCU Winlogon Shell + logs off)
  - See [home_screen.dart](file:///c:/Users/Enciris/Desktop/finalcamerabuild/lib/features/home/home_screen.dart#L28-L305)

## What’s Missing To Match Your Exact Deployment Guide
Your guide assumes a deployment layout like:
- `C:\MedicalDevice\start_all.ps1`
- `C:\MedicalDevice\App\enciris_app.exe` (Flutter bundle)
- `C:\MedicalDevice\Services\worker_bridge.exe`
- `C:\MedicalDevice\Services\control-service.exe`

Right now, `start_all.ps1` defaults to repo-relative paths (`tools\worker_bridge`, `control-service`) unless you pass `-BridgeExe` / `-ControlExe`. Your registry Shell command doesn’t pass those, so we should make the script auto-detect the `Services\` folder when deployed.

Also, the Windows exe name in this repo is currently `edlife_ccu_frontend.exe` (see [windows/CMakeLists.txt](file:///c:/Users/Enciris/Desktop/finalcamerabuild/windows/CMakeLists.txt#L1-L8)), but your guide calls it `enciris_app.exe`. We can either:
- Keep the current exe name and adjust the guide, OR
- Rename the Windows binary to `enciris_app.exe` so the device layout matches your guide exactly.

## Implementation Plan
## 1) Make `start_all.ps1` deployment-layout aware
- Update `start_all.ps1` so that when `tools\worker_bridge` / `control-service` folders are not present (typical on the medical device), it will:
  - Prefer `"$PSScriptRoot\Services\worker_bridge.exe"` and `"$PSScriptRoot\Services\control-service.exe"` automatically
  - Continue supporting explicit overrides via `-BridgeExe` / `-ControlExe`
- Keep behavior unchanged for dev usage inside the repo.

## 2) Optional: Hide console windows for Go services
- Add a switch like `-GuiServices` (or similar) so that when building on the dev machine via script it uses:
  - `go build -ldflags "-H=windowsgui" ...`
- Default remains dev-friendly (console available) unless explicitly enabled.

## 3) Make the app exe name match the guide (optional but recommended)
- Rename Windows output binary to `enciris_app.exe` by updating:
  - `BINARY_NAME` in [windows/CMakeLists.txt](file:///c:/Users/Enciris/Desktop/finalcamerabuild/windows/CMakeLists.txt#L1-L8)
  - The default `ExeName` in [start_all.ps1](file:///c:/Users/Enciris/Desktop/finalcamerabuild/start_all.ps1#L1-L15)
  - `OriginalFilename`/`ProductName` fields in [Runner.rc](file:///c:/Users/Enciris/Desktop/finalcamerabuild/windows/runner/Runner.rc#L92-L100) for consistency

## 4) Validate end-to-end against your Phase 1–6 flow
- Build Release:
  - `flutter clean`, `flutter pub get`, `flutter build windows --release`
  - Build Go services (or via updated script options)
- Smoke test “device style” locally:
  - Create a local folder that mimics `C:\MedicalDevice\...` structure
  - Run the exact registry Shell command you wrote **without** passing BridgeExe/ControlExe, to confirm auto-detection works
- Verify Service Mode:
  - 5 taps → PIN 2580 → Launch Explorer
  - Disable kiosk → returns Shell to explorer.exe (logoff)

## 5) Safety / No-data-loss workflow
- Keep all builds + services inside a single fixed folder (`C:\MedicalDevice\...`) so updates are just “copy new App/Services files”.
- Before enabling kiosk shell on the device, export the Shell value:
  - `reg export "HKCU\Software\Microsoft\Windows NT\CurrentVersion\Winlogon" C:\MedicalDevice\winlogon_backup.reg`
- Always test the new build in normal desktop mode first by running `start_all.ps1 -NoBuild -RunBinary ...` before switching Shell.

If you confirm, I’ll implement steps 1–4 in the codebase (and include step 3 only if you want the exe to be named exactly `enciris_app.exe`).