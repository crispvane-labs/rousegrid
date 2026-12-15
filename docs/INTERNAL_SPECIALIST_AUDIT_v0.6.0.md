# Rousegrid (`v0.6.0-prototype`) — Synthesized Multi-Agent Specialist Audit Report

**Audit Date:** `2026-12-15`  
**Audited Baseline Tag:** `v0.6.0-prototype`  
**Specialist Perspectives Synthesized:**
1. **WCAG 2.2 AA Accessibility Auditor** (`flutter_a11y_agent`)
2. **Hostile Architecture, Concurrency & OS-Lifecycle Critic** (`egm-design`)
3. **Pedantic Codebase & Store-Readiness Quality Auditor** (`egm-codebase-details`)

---

## Executive Scorecard

| Severity | Deduplicated Count | Primary Domains |
| :--- | :---: | :--- |
| **`CRITICAL`** | **6** | iOS `AVAudioSession` `-50` (`badParam`); unlinked `PrivacyInfo.xcprivacy` in Xcode resources; macOS `MainMenu.xib` literal `APP_NAME`; Android 16 background/lock-screen/Day-2/boot alarm lifecycle; native TTS/audio callback race & re-entrant `triggerAlarm()`; WCAG `1 Hz` `liveRegion` speech storm on active alarm card |
| **`HIGH`** | **8** | Missing `INTERNET` / `com.apple.security.network.client` for optional neural pre-cache; Keychain / Keystore secret isolation & in-app data-clear button; Android release signing (`key.properties`); `BooleanQueryEngine` dangling-operator & exact-tag parser fixes; re-syncing armed OS alarm on message/mode change; WCAG `Backspace` icon semantics & duplicate nested button wrappers; `ConstrainedBox(minHeight:)` for `200%` Dynamic Type; `RousegridHelpDialog` `CustomScrollView` landscape reflow |
| **`MEDIUM`** | **7** | `Stop Preview` auto-reset on playback completion; `GeminiKoreNeuralSynthesizer` bounded timeout/stream cap & `ensureRiffWav` `WAVE` validation; `LanguageDetector` English-stopword guard & expanded Traditional/Vietnamese cues; awaited/guarded `controller.initialize()` & startup OS schedule sync; `WidgetsBindingObserver` resume/clock-change resync; `MethodChannel` key/filename allowlists & iOS `isExcludedFromBackup`; full CycloneDX 1.5 transitive SBOM + native/bridge unit tests |
| **`LOW`** | **3** | RTL `TextField` / `saved_message_summary_text` directionality & `MaterialTapTargetSize.padded`; `Semantics(header: true)` & `colorScheme.outline` border contrast; remove unused `cupertino_icons` & align doc version strings |

---

## 1. `CRITICAL` Findings (Must Fix Before `v1.0` Release Candidate)

### `CRIT-01` — iOS `AVAudioSession` `.defaultToSpeaker` with `.playback` Throws `OSStatus -50` (`badParam`)
- **Files:** `ios/Runner/AppDelegate.swift` (`configureSpeakerSession`, `stopAllOutput`)
- **Root Cause:** `.defaultToSpeaker` is valid on iOS only with `.playAndRecord`. Passing `[.defaultToSpeaker, .duckOthers]` with `.playback` throws `AVAudioSession.ErrorCode.badParam` (`-50`) on physical iOS devices. Additionally, `stopAllOutput()` never deactivates the audio session with `.notifyOthersOnDeactivation` (leaving other apps permanently ducked) and does not observe `AVAudioSession.interruptionNotification`.
- **Remediation:** Use `.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])` (which already routes to the built-in speaker unless headphones are attached), call `setActive(false, options: .notifyOthersOnDeactivation)` when playback stops, and handle `AVAudioSession.interruptionNotification` so phone calls/Siri never deadlock awaiting futures.

### `CRIT-02` — `PrivacyInfo.xcprivacy` Not Linked in Xcode `PBXResourcesBuildPhase` (`ITMS-91053`)
- **Files:** `ios/Runner.xcodeproj/project.pbxproj`, `macos/Runner.xcodeproj/project.pbxproj`
- **Root Cause:** `ios/Runner/PrivacyInfo.xcprivacy` and `macos/Runner/PrivacyInfo.xcprivacy` exist on disk but are not listed in `PBXFileReference` / `PBXBuildFile` / `PBXResourcesBuildPhase`, so compiled `.app` bundles omit them.
- **Remediation:** Register `PrivacyInfo.xcprivacy` in `PBXResourcesBuildPhase` for both `ios/Runner.xcodeproj` and `macos/Runner.xcodeproj` (and declare user-initiated `NSPrivacyCollectedDataTypeOtherUserContent` if optional Gemini TTS pre-caching ships in production).

### `CRIT-03` — macOS `MainMenu.xib` Renders Literal `"APP_NAME"` in Window Title & App Menu
- **Files:** `macos/Runner/Base.lproj/MainMenu.xib`
- **Root Cause:** Interface Builder `.xib` strings do not auto-substitute `APP_NAME`, leaving `"About APP_NAME"`, `"Hide APP_NAME"`, `"Quit APP_NAME"`, and window title `"APP_NAME"` visible on macOS.
- **Remediation:** Replace `"APP_NAME"` placeholders in `macos/Runner/Base.lproj/MainMenu.xib` with `"Rousegrid"` and remove or wire dead placeholder menu items.

### `CRIT-04` — Mobile Lock-Screen, Background, Cold-Start, Day-2 Repeat & Reboot Alarm Delivery
- **Files:** `android/app/src/main/kotlin/com/crispvanelabs/rousegrid/RousegridAlarmReceiver.kt`, `MainActivity.kt`, `android/app/src/main/AndroidManifest.xml`, `ios/Runner/AppDelegate.swift`, `lib/src/alarm/alarm_schedule_coordinator.dart`, `lib/src/alarm/daily_alarm_schedule_model.dart`
- **Root Cause:**
  1. Android 16 (`API 36`) blocks direct `context.startActivity(...)` from a background `BroadcastReceiver` without a `CATEGORY_ALARM` notification + `fullScreenIntent` / Foreground Service, and `MainActivity` lacks `showWhenLocked` / `turnScreenOn`.
  2. `EXTRA_ALARM_TRIGGERED` is not consumed in `MainActivity` (`onCreate`/`onNewIntent`), and cold-starting milliseconds after `HH:MM:00.000` causes `nextTriggerAfter(now)` to roll straight to tomorrow without ringing today.
  3. `AlarmManager.setAlarmClock` is one-shot (Day 2 is not rescheduled in `RousegridAlarmReceiver`, and `BOOT_COMPLETED` / `TIME_SET` / `TIMEZONE_CHANGED` are not registered).
  4. On iOS, backgrounded `UNNotificationRequest` plays a 1-second `.default` chime instead of a looping `< 30s` custom alarm `.caf` / `AlarmKit` alert + `UNUserNotificationCenterDelegate` foreground trigger.
- **Remediation:** Add Android Foreground Service / `fullScreenIntent` `NotificationChannel`, `showWhenLocked`/`turnScreenOn`, `EXTRA_ALARM_TRIGGERED` bridge handoff, automatic Day-2 rescheduling, and `BOOT_COMPLETED` / time-change receivers; on iOS, write a `< 30s` notification `.caf` loop to `Library/Sounds` (and `AlarmKit` bridge where entitled) plus `UNUserNotificationCenterDelegate` foreground/tap handoff.

### `CRIT-05` — NativePlayback Completion Token Race, Re-Entrant `triggerAlarm()`, and `dispose()` Hardware Teardown
- **Files:** `lib/src/alarm/alarm_sequencer_controller.dart`, `ios/Runner/AppDelegate.swift`, `macos/Runner/MainFlutterWindow.swift`, `android/app/src/main/kotlin/com/crispvanelabs/rousegrid/MainActivity.kt`
- **Root Cause:** Asynchronous `didCancel` / `onStop` callbacks from a stopped utterance can resolve the single untagged `pendingPlaybackCompletion` slot of a newly started utterance; concurrent manual + scheduled `triggerAlarm()` calls across `await _stopInternal(...)` can overwrite `_cutoffTimer`; `_defaultPauseScheduler` accumulates `.then(...)` closures on `cancelCompleter.future`; and `dispose()` does not invoke `_bridge.stopPlayback()` / `_bridge.stopVibration()`.
- **Remediation:** Tag native playback/utterance callbacks with a monotonic `playbackId` / active utterance reference, serialize `triggerAlarm()`/`stopAlarm()` cleanly, complete `pendingPlaybackResult` on Android TTS init failure, and invoke native `stopPlayback()`/`stopVibration()` in `dispose()`.

### `CRIT-06` — WCAG 2.2 AA `1 Hz` `liveRegion` Screen-Reader Storm & Missing Focus Handoff on Active Alarm Card
- **Files:** `lib/src/features/preset_message/preset_message_screen.dart`
- **Root Cause:** Wrapping the entire `active_alarm_ringing_card` (including the 1-second `alarm_countdown_text` ticker) in `Semantics(liveRegion: true)` causes VoiceOver and TalkBack to re-read the entire card every second, drowning out the spoken reminder and obstructing navigation to `STOP ALARM`.
- **Remediation:** Scope `Semantics(liveRegion: true, container: true)` strictly to `alarm_phase_status_text` (announcing only phase transitions) and move focus (`autofocus: true` / `FocusNode.requestFocus()`) directly to `STOP ALARM` when ringing begins.

---

## 2. `HIGH` Findings

1. **`HIGH-01` — Network Permission / Entitlement Missing for Opt-In Gemini Neural Pre-Cache:** Add `android.permission.INTERNET` to `android/app/src/main/AndroidManifest.xml` and `com.apple.security.network.client = true` to `macos/Runner/Release.entitlements` & `DebugProfile.entitlements`.
2. **`HIGH-02` — Keychain / Android Keystore Secret Isolation & In-App Cache/Data Reset (`MASVS-STORAGE-1` & `PRIVACY.md` Parity):** Store user-supplied API keys in iOS/macOS Keychain and Credential-Encrypted Android Keystore (never unencrypted Direct-Boot `SharedPreferences`), fence or remove `--dart-define=GEMINI_API_KEY`, write Android temp playback bytes safely after `stopAllOutput()`, and add an in-app **Clear Cached Audio & Reset Local Data** action matching `PRIVACY.md`.
3. **`HIGH-03` — Android Release Signing Configuration:** Support `key.properties` release signing in `android/app/build.gradle.kts` instead of unconditional `signingConfigs.getByName("debug")`.
4. **`HIGH-04` — `BooleanQueryEngine` Dangling-Operator & Exact-Tag Parser Hardening:** Stop `_parseOr()`/`_parseAnd()`/`_parsePrimary()` at `_TokenType.rparen` without consuming operators across group boundaries, ignore empty `""`/`()` operands cleanly, match `tag:` per-tag (with prefix `*` support) rather than substring across joined tags, and support `body:`/`id:`/`fields` search.
5. **`HIGH-05` — Re-Sync Armed Native Daily Alarm When Output Mode or Saved Message Changes:** Whenever `_dailySchedule.isEnabled` is `true`, automatically re-invoke `_bridge.scheduleNativeDailyAlarm(...)` inside `savePresetMessage()` and `setAlarmOutputMode()`.
6. **`HIGH-06` — WCAG 2.2 AA Semantics Hygiene (`Backspace` Label & Duplicate Wrapper Removal):** Add `semanticLabel: 'Backspace'` to `Icons.backspace_outlined` on `numpad_key_backspace`, remove redundant outer `Semantics(button: true, ...)` wrappers around standard Material buttons/chips, and add `inMutuallyExclusiveGroup: true` + `excludeSemantics: true` on `output_mode_*` radio cards.
7. **`HIGH-07` — `200%` Dynamic Type Vertical Growth (`ConstrainedBox(minHeight:)`):** Replace rigid `SizedBox(height: ...)` wrappers on buttons and number-pad keys with `ConstrainedBox(constraints: BoxConstraints(minHeight: ...))` so scaled `200%` labels expand vertically without clipping.
8. **`HIGH-08` — `RousegridHelpDialog` Unified Scroll Reflow in Landscape & `200%` Text Scale:** Replace the fixed top `Column` + `Expanded(ListView)` in `help_center_dialog.dart` with a unified `CustomScrollView` and `Wrap` card headers so expanding operator chips in short mobile landscape viewports never overflows.

---

## 3. `MEDIUM` & `LOW` Findings

1. **`MED-01` — Auto-Clear `Stop Preview` When Speaker Preview Completes:** Await completion (or listen for completion) in `previewVoiceOnSpeaker()` without holding `_isBusy = true` so `Stop Preview` disappears automatically when speech ends.
2. **`MED-02` — Bounded Neural HTTP Timeout, Stream Cap & Strict RIFF `WAVE` Validation:** Cap total `GeminiKoreNeuralSynthesizer` synthesis latency (`<= 10s`), abort immediately on HTTP `400/401/403`, bound HTTP response bytes (`<= 8 MB`), validate `RIFF` + `WAVE` + non-empty even-byte PCM alignment in `ensureRiffWav`, and debounce API-key persistence.
3. **`MED-03` — `LanguageDetector` English-Stopword Guard & Expanded Script Cues:** Score core English stopwords so English cognates (`"no"`, `"cafe"`, `"air"`) cannot misroute English text to `es-ES`/`id-ID`, normalize curly apostrophes (`’` -> `'`), and expand Traditional Chinese (`鬧鐘`, `響`, `記`, `別`) and Vietnamese tonal vowel sets.
4. **`MED-04` — Startup `initialize()` Race Guard & `WidgetsBindingObserver` Lifecycle Resync:** Guard early edits during `initialize()`, re-verify native OS schedule registration on startup when `isEnabled == true`, observe `AppLifecycleState.resumed` to recompute `_syncScheduleTimer()`, and throttle hour/minute countdown rebuilds.
5. **`MED-05` — `MethodChannel` Key/Filename Allowlists & iOS `isExcludedFromBackup`:** Restrict `loadString`/`saveString` keys to `^rousegrid\.` and WAV cache filenames to `^kore_[A-Za-z0-9_-]+_[0-9a-f]{16}\.wav$`, cap cached WAV size/count, and set `isExcludedFromBackup = true` on regenerable cached audio files.
6. **`MED-06` — Complete CycloneDX `1.5` SBOM & Bridge/Guideline Automated Tests:** Populate `sbom.cyclonedx.json` with pinned SDK/package versions from `pubspec.lock`, add `MethodChannelVoiceBridge` & `meetsGuideline(...)` accessibility tests, and remove unused `cupertino_icons`.
7. **`LOW-01` — RTL Directionality, Desktop `MaterialTapTargetSize.padded`, Landmarks & Border Contrast:** Pass `textDirection:` directly on `TextField` and `saved_message_summary_text`, use `AlignmentDirectional.centerEnd`, set `MaterialTapTargetSize.padded` in `ThemeData`, add `Semantics(header: true)` landmarks, and use `colorScheme.outline` on unselected `output_mode_*` borders.
