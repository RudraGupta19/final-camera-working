## What’s Slowing the UI Today
- The UI calls camera controls by spawning `ecurl.exe` as a new process for each change (including slider drags). This happens in [ecurl_direct.dart](file:///c:/Users/Enciris/Desktop/finalcamerabuild/lib/services/ecurl_direct.dart#L795-L846) via `Process.run(... runInShell: true)`, which is expensive and can saturate the machine.
- Sliders fire hardware calls on every `onChanged` tick without throttling/awaiting, so many overlapping calls queue up:
  - [primary_screen.dart](file:///c:/Users/Enciris/Desktop/finalcamerabuild/lib/features/primary/primary_screen.dart#L436-L485)
  - [colour_screen.dart](file:///c:/Users/Enciris/Desktop/finalcamerabuild/lib/features/colour/colour_screen.dart#L262-L280)
  - [advanced_screen.dart](file:///c:/Users/Enciris/Desktop/finalcamerabuild/lib/features/advanced/advanced_screen.dart#L245-L258)
- Websocket state updates can rebuild more UI than needed (potentially often): [home_screen.dart](file:///c:/Users/Enciris/Desktop/finalcamerabuild/lib/features/home/home_screen.dart#L44-L60)

## Phase 1 (Fast Wins: biggest responsiveness gain)
1. **Stop shell-spawning for ecurl**
   - Change `Process.run(ecurlPath, args, runInShell: true)` to `runInShell: false` in `_run`, `_runOut`, `_runAll` in [ecurl_direct.dart](file:///c:/Users/Enciris/Desktop/finalcamerabuild/lib/services/ecurl_direct.dart#L795-L846).
   - Keep using the absolute `ecurlPath` (already passed as `C:\Lautrec\cv40\bin\ecurl.exe`).
2. **Add a single serialized command queue inside `DirectEcurl`**
   - Ensure camera commands execute one-at-a-time (prevents command storms).
   - Add “latest-wins” coalescing per setting key (brightness/contrast/zoom/etc.) so intermediate slider values are dropped.
3. **Throttle slider-driven writes**
   - In each slider `onChanged`, update UI immediately (`setState`) but only send hardware updates at a limited rate (e.g., every 30–50ms) and/or on `onChangeEnd` for heavy settings.
   - Apply consistently across Primary/Colour/Advanced screens (links above).

## Phase 2 (Reduce unnecessary rebuilds / polish interactions)
1. **Reduce websocket-triggered rebuild scope**
   - In [home_screen.dart](file:///c:/Users/Enciris/Desktop/finalcamerabuild/lib/features/home/home_screen.dart#L44-L60), only call `setState` when the state actually changes.
   - Optionally move `_state` into a `ValueNotifier` and rebuild only the widgets that need it.
2. **Contain paint work for sliders and SVG-heavy widgets**
   - Add `RepaintBoundary` around custom-painted slider elements in [styled_slider.dart](file:///c:/Users/Enciris/Desktop/finalcamerabuild/lib/widgets/styled_slider.dart) so slider drags don’t repaint siblings.
   - Precache frequently-used SVGs on startup to avoid first-interaction hitches.
3. **Keyboard/focus reliability (helps perceived responsiveness)**
   - Guard `requestFocus()` calls so they don’t churn focus unnecessarily; consider `Shortcuts/Actions` later for cleaner handling.

## Phase 3 (Best-possible speed, larger change)
- Replace per-command `ecurl.exe` calls with the existing local service approach (HTTP/WebSocket) so Flutter sends commands over localhost instead of spawning processes.
  - This yields the biggest end-state responsiveness, especially for continuous controls.

## Verification (How we’ll prove it’s faster)
- Add lightweight timing logs around camera command dispatch (queue depth, time-to-apply) and run Flutter DevTools Performance to verify:
  - Lower frame build times during slider drags
  - Fewer concurrent camera commands
  - Faster perceived response for each control

If you confirm this plan, I’ll implement Phase 1 first (queue + throttling + no-shell process runs), then validate responsiveness in-app before moving to Phase 2.