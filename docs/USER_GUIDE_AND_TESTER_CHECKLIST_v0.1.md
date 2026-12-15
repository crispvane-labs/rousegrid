# Rousegrid — User Guide & Structured Tester Checklist (`v0.6.3-rc1`)

**Build Version:** `1.0.0+1` (`v0.6.3-rc1`)  
**Target Platform & OS Version:** `iOS 26/27` · `Android 16 (API 36)` · `macOS 26/27`  
**Test Environment:** `Clean OS User Profile / Physical Device / Simulator`  
**Baseline Verification Date:** `2026-12-15`

---

## Part A — Visual User Guide (Step-by-Step Workflows)

1. **First-Run Onboarding & Zero-PII Local State:**
   - Launches in `< 2s` with zero account sign-in wall, zero analytics telemetry, and default wake-up coffee reminder ready offline.
2. **Core Workflow 1 — Multilingual Preset Message & Lifelike Female Voice Personalization:**
   - Enter any action reminder in the **Preset Spoken Reminder Message** textbox (up to `280` characters, e.g., English or Mandarin `中文`).
   - Rousegrid automatically detects the typed language (`en-AU`, `zh-CN`, `zh-TW`, `ja-JP`, `ko-KR`, `vi-VN`, `es-ES`, `fr-FR`, `de-DE`, `ar-SA`, etc.) and selects the matching native female voice accent and prosody (`Kore` 24 kHz neural female voice for bundled/cached presets, or 100% offline on-device enhanced female voice).
   - Tap **Save Preset Message** and **Preview Female Voice** to verify speaker output.
3. **Core Workflow 2 — Wake-Up Alarm Audio Loop (`2 Non-Verbal Sounds × 2` → Spoken Loop + `2s` Silence):**
   - Tap **Trigger Wake-Up Alarm Now** (or allow the **Daily Wake-Up Alarm** clock schedule to fire automatically).
   - Rousegrid rings two non-verbal bell tones twice (`1 of 2` -> `2 of 2`), then speaks the saved reminder message aloud on a continuous loop with an exact **2-second silence** between repetitions until you tap the high-contrast `64` dp **STOP ALARM** button or the maximum alert time limit expires.
4. **Core Workflow 3 — Number-Pad Max Alert Time Limit (`30`-Minute Default):**
   - Default maximum alert duration is **`30` minutes**.
   - Tap **Set Max Time Limit (Number Pad)** to enter a custom `1–180` minute cutoff using the on-screen `0–9` keypad, or tap **Reset to 30 mins (Default)**.
5. **Core Workflow 4 — 3-Way Alarm Output Mode Toggle:**
   - Choose **Audible Only** (speaker only), **Audible + Vibration** (speaker + synchronized hardware vibration pulses), or **Vibration Only** (`0 dB` silent speaker with rhythmic vibration pulses and bold on-screen reminder text).
6. **Core Workflow 5 — Standardized `Help` (`Tockslip`/`Sheafmark` Boolean Search) & `Settings` Menu Bar:**
   - Top menu bar row presents **`Help`** and **`Settings`** sorted alphabetically (`Settings` -> `Switch Light/Dark modes` and `Clear Cached Audio & Reset Local Data`).
   - **`Help`** presents **`Search Help`** fixed at the top (supporting `AND`, `OR`, `NOT`, `(...)`, `"exact phrase"`, `-exclude`, `vibrat*` prefix wildcards, and `section:` / `tag:` qualifiers), followed alphabetically by `Features and Usage guide`, `Insert Search Operator`, `Legal & Licenses`, `Privacy & Security`, `Report a Concern`, `Search Operator & Command Reference`, and `Third Party Notices & Consent` (plus `About` on mobile targets; `About Rousegrid` under the `Rousegrid` app menu on macOS).

---

## Part B — Structured Tester Verification Checklist

### 1. Clean-Install & Sandbox Integrity
- [ ] Installed and launched cleanly on a clean device profile / clean macOS user account with zero missing-cache crashes.
- [ ] *(macOS)* Closing main window via red `X` reopens cleanly when clicking the `Rousegrid` Dock icon, and system menu displays `About Rousegrid` / `Hide Rousegrid` / `Quit Rousegrid`.
- [ ] *(Android)* Configured for `targetSdk = 36`, R8 shrinking, uncompressed `16 KB` ELF native library alignment, `CATEGORY_ALARM` full-screen lock-screen launch (`showWhenLocked`/`turnScreenOn`), Day-2 repeat & `LOCKED_BOOT_COMPLETED` rescheduling, and Credential-Encrypted `AndroidKeyStore` secret isolation.
- [ ] *(iOS / macOS)* `PrivacyInfo.xcprivacy` bundled in compiled `.app` resources (`plutil -lint`), Keychain secret isolation, and `< 30s` custom alarm notification sound (`Library/Sounds/rousegrid_alarm_loop.wav`) with foreground/tap handoff.

### 2. Visual Layout, Responsiveness & WCAG 2.2 AA Accessibility
- [ ] Light Mode and Dark Mode (`Settings` -> `Switch Light/Dark modes`) render with `>= 4.5:1` text contrast.
- [ ] Narrow portrait (`390x844`) and short landscape (`800x420`) viewports scroll cleanly with zero `RenderFlex` overflows or unreachable buttons.
- [ ] Interactive controls meet `>= 48x48` dp/pt touch targets (`64` dp on **STOP ALARM**) and expose screen-reader semantics for VoiceOver and TalkBack.

### 3. Resilience, Offline & Security Edge Cases
- [ ] **Airplane Mode / 100% Offline:** Bundled `Kore` English/Mandarin voice presets, custom on-device female TTS, `2×2` alarm chimes, `2s` loop timing, number-pad cutoff, vibration modes, daily clock trigger, and `Search Help` all function 100% offline with zero crashes or infinite spinners.
- [ ] **Input Validation:** Empty, whitespace-only, symbol-only, or `> 280`-char messages and `0` / empty / `> 180`-min number-pad entries are safely blocked with clear human-readable validation messages.
- [ ] **Zero-PII Audit:** `audit_project.py --strict` reports `0` errors and `0` warnings across `github`, `android`, and `ios`.

---

## Part C — Tester Sign-Off & Defect Log

| ID | Severity (`Blocker`/`High`/`Med`/`Low`) | Screen / Flow | Reproduction Steps | Expected vs. Actual | Vision-Aligned Disposition |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `T-01` | | | | | |

**Overall Verdict:** `[ ] PASS for Next Lifecycle Gate` / `[ ] HOLD — Requires Fix & Automated RC Re-Audit`
