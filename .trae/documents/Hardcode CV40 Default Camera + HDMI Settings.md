## Goal

* Generate a single deployable folder you can copy to another Windows user/machine and run in kiosk mode with app + bridges + Arduino controls.

## Package Contents (Required)

* `start_all.ps1`, `stop_all.ps1`

* `serial_keybridge.py` (Arduino → keystrokes)

* `App\` = full Flutter Windows Release bundle (entire `build\windows\x64\runner\Release\` contents)

* `Services\`

  * `worker_bridge.exe`

  * `control-service.exe`

  * `config.json` (copied from `control-service\config.json`)

* **Prereq**: `config.json` currently points to `C:\Lautrec\cv40\bin\ecurl.exe` (must exist or we ship `ecurl.exe` and update config).

## Implementation (Code)

1. Extend `start_all.ps1` with packaging mode:

   * Add `-MakePackage` and `-PackageDir`.

   * Build Flutter Release + Go services.

   * Copy files into the package layout above.
2. Make Arduino bridge self-contained (recommended):

   * Add bundled-Python detection so the package can include `python\python.exe` (or `Services\python\python.exe`) and not rely on system Python + pyserial.

## Transfer Strategy (To Other User)

* Copy the package into a machine-wide location like `C:\MedicalDevice\` (preferred) so it’s not tied to any user profile.

* Apply permissions so the kiosk user can read/execute and write to `C:\ProgramData\Enciris\...` paths.

## Kiosk Strategy

* Windows 10 Pro: use existing HKCU Winlogon Shell override (“Enable Kiosk” in the app) rather than WESL Shell Launcher.

* If you later move to Enterprise/IoT Enterprise: optionally add WESL Shell Launcher admin script.

## Verification

* Run from package folder:

  * `start_all.ps1 -NoBuild -ServiceOnly` (services + Arduino bridge)

  * `start_all.ps1 -NoBuild -RunBinary -ExeDir .\App` (app fullscreen, no title bar)

* Reboot test with kiosk enabled for kiosk user.

