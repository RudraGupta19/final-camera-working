# Windows Kiosk Roadmap (Pro and IoT Enterprise)

Goal: Power on → no Windows branding/login/popups → services start → your app opens as the only UI, with clean shutdown when the app exits.

This roadmap gives two paths:
- Windows 10 Pro “quick kiosk” using autologon and Scheduled Tasks
- Windows IoT Enterprise “full kiosk” using Shell Launcher to replace Explorer with your app


## What You Already Have

- Start script with service supervision and service-only mode:
  - [start_all.ps1](file:///c:/Users/Enciris/Desktop/frontend-amd-camera-main/start_all.ps1)
  - Flags:
    - `-ServiceOnly`: start background services (Go bridge + Nano bridge) and exit
    - `-RunBinary`: run compiled app exe; stops services when the app exits
- Clean stop script:
  - [stop_all.ps1](file:///c:/Users/Enciris/Desktop/frontend-amd-camera-main/stop_all.ps1)
- Nano key bridge (Arduino → keystrokes):
  - [serial_keybridge.py](file:///c:/Users/Enciris/Desktop/frontend-amd-camera-main/serial_keybridge.py)
- App icon customization for Windows:
  - [Runner.rc](file:///c:/Users/Enciris/Desktop/frontend-amd-camera-main/windows/runner/Runner.rc)


## Path A: Windows 10 Pro (Quick Kiosk)

This path does not replace the shell; it uses autologon + Scheduled Tasks to approximate kiosk behavior. The Windows boot logo remains; you hide UI via policies and bring your app up full-screen immediately.

### 1) Create a kiosk user and enable autologon

- Use Sysinternals Autologon (recommended) or registry keys:
  - HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon
    - `AutoAdminLogon` = `"1"`
    - `DefaultUserName` = `"kiosk"`
    - `DefaultPassword` = `"your_password"`

### 2) Start background services at system startup

- Go worker bridge: run at boot with highest privileges

```cmd
schtasks /Create /TN "EncirisWorkerBridge" /SC ONSTART /RU "SYSTEM" /RL HIGHEST ^
  /TR "\"C:\\Path\\to\\tools\\worker_bridge\\worker_bridge.exe\"" /F
```

- Nano key bridge (Python): run at boot; specify COM port if needed

```cmd
schtasks /Create /TN "EncirisKeyBridge" /SC ONSTART /RU "SYSTEM" /RL HIGHEST ^
  /TR "\"C:\\Path\\to\\py.exe\" C:\\Path\\to\\frontend-amd-camera-main\\serial_keybridge.py COM4" /F
```

- Alternatively, start both via the start script in service-only mode:

```cmd
schtasks /Create /TN "EncirisServices" /SC ONSTART /RU "SYSTEM" /RL HIGHEST ^
  /TR "powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\\Path\\to\\frontend-amd-camera-main\\start_all.ps1 -ServiceOnly -NanoComPort COM4" /F
```

### 3) Launch the app at user logon with supervision

- Recommended: use the start script to run the compiled exe, so services stop when the app closes

```cmd
schtasks /Create /TN "EncirisApp" /SC ONLOGON /RU "kiosk" /RL HIGHEST ^
  /TR "powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\\Path\\to\\frontend-amd-camera-main\\start_all.ps1 -RunBinary" /F
```

### 4) Hide Windows UI (Group Policy)

- Disable lock screen
  - Computer Configuration → Administrative Templates → Control Panel → Personalization → “Do not display the lock screen”
- Hide notifications and Action Center
  - Computer Configuration → Administrative Templates → Start Menu and Taskbar → “Turn off notifications”
- Turn off consumer features/tips
  - Computer Configuration → Administrative Templates → Windows Components → Cloud Content → “Turn off consumer features”
- Windows Update behavior (avoid intrusive prompts)
  - Computer Configuration → Administrative Templates → Windows Components → Windows Update → “Configure Automatic Updates”
- Power plan and sleep
  - Set High Performance and disable sleep for both system and kiosk user

### 5) Branding

- App icon and splash:
  - Update icon at [Runner.rc](file:///c:/Users/Enciris/Desktop/frontend-amd-camera-main/windows/runner/Runner.rc)
  - Show a full-screen splash immediately in your app to cover any residual OS visuals
- Boot logo: cannot be removed on Pro; minimize time-to-shell

### 6) Clean shutdown

- If launched via `-RunBinary`, services stop automatically when the app exits
- Otherwise, call [stop_all.ps1](file:///c:/Users/Enciris/Desktop/frontend-amd-camera-main/stop_all.ps1) on logoff/shutdown


## Path B: Windows IoT Enterprise (Full Kiosk)

This path uses Shell Launcher to replace Explorer with your app for the kiosk user. It requires reimaging with IoT Enterprise and appropriate licensing.

### 1) Acquire IoT Enterprise media and license

- Contact a Microsoft IoT distributor (e.g., Arrow, Avnet) to purchase Windows 10 IoT Enterprise LTSC
- Create bootable USB from IoT Enterprise ISO

### 2) Install and activate IoT Enterprise

- Reimage the device with IoT Enterprise LTSC
- Install drivers/tooling and deploy your app binary

### 3) Create kiosk user and enable autologon

- Use Sysinternals Autologon or Winlogon registry keys, same as Path A

### 4) Replace Explorer with your app (Shell Launcher v2)

- Configure Shell Launcher for the kiosk user so your app exe is the shell
- Implementation options:
  - Provisioning package (Windows Configuration Designer) with Shell Launcher policy
  - Group Policy/MDM policy for Shell Launcher (Win32 shell) targeting the kiosk user
  - WMI Bridge/PowerShell scripts to set Shell Launcher mappings
- Shell command can be your app exe directly or the start script to supervise services:
  - `powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\Path\to\frontend-amd-camera-main\start_all.ps1 -RunBinary`

### 5) Start services before shell

- Worker bridge as a Windows service (starts at boot):

```cmd
sc.exe create EncirisWorkerBridge binPath= "C:\\Path\\to\\tools\\worker_bridge\\worker_bridge.exe" start= auto
sc.exe description EncirisWorkerBridge "Enciris CV40 worker bridge"
sc.exe start EncirisWorkerBridge
```

- Nano key bridge at startup (Scheduled Task or service wrapper):

```cmd
schtasks /Create /TN "EncirisKeyBridge" /SC ONSTART /RU "SYSTEM" /RL HIGHEST ^
  /TR "\"C:\\Path\\to\\py.exe\" C:\\Path\\to\\frontend-amd-camera-main\\serial_keybridge.py COM4" /F
```

### 6) Harden kiosk UX (Policies)

- Disable lock screen, notifications, consumer features (same policies as Path A)
- Set power plan to never sleep
- Tune Windows Update to avoid prompts during operation

### 7) Branding

- App icon and splash:
  - Update icon at [Runner.rc](file:///c:/Users/Enciris/Desktop/frontend-amd-camera-main/windows/runner/Runner.rc)
  - Use full-screen app splash to present brand immediately
- Boot logo: cannot be fully replaced; minimize time-to-shell and show splash early

### 8) Clean shutdown

- If the shell runs `-RunBinary`, services stop when the app exits
- Otherwise call [stop_all.ps1](file:///c:/Users/Enciris/Desktop/frontend-amd-camera-main/stop_all.ps1) on shell exit


## Service Mode Integration (Both Paths)

- Background-only start:

```cmd
powershell -NoProfile -ExecutionPolicy Bypass -File .\start_all.ps1 -ServiceOnly -NanoComPort COM4
```

- Supervised app launch (recommended):

```cmd
powershell -NoProfile -ExecutionPolicy Bypass -File .\start_all.ps1 -RunBinary
```

- Manual stop:

```cmd
powershell -NoProfile -ExecutionPolicy Bypass -File .\stop_all.ps1
```


## Validation Checklist

- Device powers on and autologons to kiosk user
- Worker bridge process is running at boot
- Nano key bridge process is running at boot
- App opens full-screen with your branding
- Closing the app stops background services (if supervised)
- No lock screen, notifications, or disruptive prompts appear


## Troubleshooting

- COM port busy (Arduino upload or runtime)
  - Stop Nano bridge with [stop_all.ps1](file:///c:/Users/Enciris/Desktop/frontend-amd-camera-main/stop_all.ps1) before uploading
- App not launching
  - Ensure the Windows exe exists; run `flutter build windows` if missing
  - Verify Scheduled Task runs with correct user and Run Level
- Services not present at app start
  - Prefer true Windows service for the worker bridge on IoT
  - Use ONSTART Scheduled Tasks or service wrappers for the Nano bridge

