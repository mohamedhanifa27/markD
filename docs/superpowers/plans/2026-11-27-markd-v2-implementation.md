# markD v2 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Upgrade `markD` (`com.autobunk.seventyfive`) with global multi-country/timezone holidays, native `markD` intro (`3s` particle assembly + ringer-aware `sched3` chime, no Replay button), native `markD Loadingv1` loader, `logo.png`/`mark_vector.svg` branding, an interactive in-app fluid Dynamic Island + rich Android countdown notifications, and spring-driven animations across all screens.

**Architecture:** Extend `SemesterConfig` and SQLite schema to `v2` with `timezone_id`, pair bundled 2026–2027 multi-country holidays (`world_holidays_2026_2027.json`) with optional `date.nager.at` live sync and timezone-aware alarms, synthesize `markD Intro.html`'s graphics + `sched3` audio natively in Flutter Canvas + Android `MediaPlayer` (`STREAM_MUSIC`, `RINGER_MODE_NORMAL` check), and mount a reactive `DynamicIslandController` / morphing capsule in `HomeShell`.

**Tech Stack:** Flutter (Dart 3.13, Cupertino, CustomPainter, Ticker), Riverpod 3.x, `sqflite` (v2 migration), `flutter_local_notifications`, `timezone` (`latest_10y`), `flutter_timezone`, `home_widget`, `fl_chart`, `table_calendar`, Native Kotlin (`MainActivity.kt`, `AutoBunkWidgetProvider.kt`).

**Spec:** [2026-11-27-markd-v2-design.md](file:///d:/markd/docs/superpowers/specs/2026-11-27-markd-v2-design.md)

## Global Constraints

- App brand name is `markD` everywhere (`AndroidManifest.xml`, `HomeScreen` widget, UI wordmark, intro, tests).
- Strict Apple-inspired monochrome chrome (`#000000`, `#111113`, `#1C1C1E`, `#FFFFFF`, `#A1A1A6`, `#6E6E73`) + strict Green (`#30D158`), Orange (`#FF9F0A`), Red (`#FF453A`) attendance indicators only; zero emojis in UI; `80% PixelCode` / `20% Poppins`.
- Intro (`MarkDIntroOverlay`) has NO Replay button, supports tap-anywhere-to-skip, respects phone silent/vibrate/media volume (`AudioManager.ringerMode == RINGER_MODE_NORMAL` and volume > 0), and runs concurrently over DB startup (`< 1s` first-frame target).
- Offline-first guarantee: bundled regions (`tryOnline = false`) never require network; non-bundled ISO-2 codes or explicit `"Sync Latest Online"` fetch nationwide (`global == true`) holidays via `date.nager.at` with 5s timeout and graceful fallback.
- Release `arm64-v8a` split APK must stay `< 15 MB`.
- Every animation honors `MediaQuery.disableAnimationsOf(context)`.

## Review Focus

- Existing v1 SQLite database upgrade (`v1 → v2`) must add `timezone_id` cleanly without dropping user logs, subjects, slots, holidays, or tasks (and guard repeated/idempotent upgrade calls).
- Unknown or invalid `timezone_id` or missing location in headless unit tests (where `tz_data` isn't initialized) must fall back safely to local `DateTime.now()` without crashing.
- Dynamic Island quick actions (`Mark Bunked` on Priority 2 class) must still invoke Smart Bunk Guard when an uncompleted task exists on that date, flash `Undo` toast feedback, and prevent stale alerts from sticking after `Bunk` / `Cancel` / `Mark Done` / `Dismiss`.
- `date.nager.at` returning regional (`global: false`) holidays, empty lists, non-200 HTTP, or offline timeouts must never overwrite existing custom holidays or crash onboarding/settings.
- Intro audio MethodChannel must safely no-op on non-Android platforms (Windows unit/widget test environment) and release Android `MediaPlayer` resources cleanly on skip or completion.

---

### Task 1: SQLite v2 Migration & Timezone-Aware `SemesterConfig` + `AppDateUtils`

**Files:**
- Modify: `d:\markd\lib\core\models\semester_config.dart`
- Modify: `d:\markd\lib\core\database\db_helper.dart`
- Modify: `d:\markd\lib\core\utils\date_utils.dart`
- Modify: `d:\markd\lib\core\services\auto_attendance_engine.dart`
- Test: `d:\markd\test\v2_features_test.dart`

**Interfaces:**
- Produces:
  - `SemesterConfig({..., String timezoneId = 'Asia/Kolkata'})` with `toMap()['timezone_id']`, `fromMap`, `copyWith`
  - `DatabaseHelper.upgradeSchema(Database db, int oldVersion, int newVersion)` (`_dbVersion = 2`)
  - `AppDateUtils.nowInTimezone(String? timezoneId, {DateTime? clockUtc})`
  - `AutoAttendanceEngine.reconcileAttendance({DateTime? now})` & `computeDashboardSnapshot({DateTime? now})` using `AppDateUtils.nowInTimezone(config.timezoneId)` when `now == null`.

- [ ] **Step 1: Write failing unit tests for v1→v2 SQLite migration and timezone resolution**
  - Create `d:\markd\test\v2_features_test.dart` verifying opening a v1 schema DB (without `timezone_id` column, pre-populated with a `semester_config` row), invoking `DatabaseHelper.upgradeSchema(db, 1, 2)`, reading `getSemesterConfig()` returns `timezoneId == 'Asia/Kolkata'`, saving `'America/New_York'` persists `'America/New_York'`, and `AppDateUtils.nowInTimezone('America/New_York', clockUtc: DateTime.utc(2026, 11, 27, 15, 0))` returns `10:00` local wall-clock components (and falls back gracefully for unknown zone IDs).
- [ ] **Step 2: Run test to verify it fails**
  - Run: `flutter test test/v2_features_test.dart`
  - Expected: FAIL (`timezoneId` / `upgradeSchema` / `nowInTimezone` undefined).
- [ ] **Step 3: Implement `SemesterConfig.timezoneId`, `DatabaseHelper` v2 schema + idempotent `upgradeSchema`, `AppDateUtils.nowInTimezone`, and engine integration**
  - Update `semester_config.dart`, `db_helper.dart` (`_dbVersion = 2`, `PRAGMA table_info(semester_config)` guard before `ALTER TABLE`), `date_utils.dart` (safely catching uninitialized `tz` / unknown location), and `auto_attendance_engine.dart`.
- [ ] **Step 4: Run tests to verify pass**
  - Run: `flutter test test/v2_features_test.dart test/attendance_engine_test.dart`
  - Expected: PASS (all cases green).

---

### Task 2: Global Multi-Country & Timezone Holiday Engine (`world_holidays_2026_2027.json` + Nager.Date Hybrid)

**Files:**
- Create: `d:\markd\assets\holidays\world_holidays_2026_2027.json`
- Modify: `d:\markd\pubspec.yaml` (register `world_holidays_2026_2027.json`)
- Modify: `d:\markd\lib\core\services\holiday_service.dart`
- Modify: `d:\markd\lib\core\services\notification_service.dart`
- Test: `d:\markd\test\v2_features_test.dart`

**Interfaces:**
- Consumes: `SemesterConfig.timezoneId`, `DatabaseHelper.replaceGovernmentHolidays`
- Produces:
  - `RegionOption({required String code, required String name, required String group, required String defaultTimezone, String? iso2Country, bool isBundled = true})`
  - `HolidayService.supportedRegions` (India States + US, GB, CA, AU, DE, FR, SG, AE, JP, KR, MY) + `supportedTimezones`
  - `HolidayService.detectRegionAndTimezone(String deviceTimezone)`
  - `HolidayService.preloadHolidaysForRegion(String regionCode, {bool tryOnline = false, http.Client? client})`
  - `NotificationService.rescheduleAllAlarms(...)` resolving `tz.getLocation(config.timezoneId)` and setting `usesChronometer: true`, `chronometerCountDown: true` on class alerts.

- [ ] **Step 1: Write failing tests for multi-country offline holidays, timezone auto-detection, and `date.nager.at` nationwide (`global: true`) parsing + fallback**
  - Add tests to `test/v2_features_test.dart` covering bundled holiday loading for `US`, `GB`, `SG`, `JP`, `TN-IN`; verifying `detectRegionAndTimezone('America/New_York')` → `US`; mocking HTTP `date.nager.at` returning mix of `global: true` and `global: false` ensuring only nationwide (`global: true`) holidays are imported; and verifying timeout/network failure falls back gracefully.
- [ ] **Step 2: Run test to verify it fails**
  - Run: `flutter test test/v2_features_test.dart`
  - Expected: FAIL (`world_holidays_2026_2027.json` / `detectRegionAndTimezone` / online sync missing).
- [ ] **Step 3: Create `world_holidays_2026_2027.json` & implement updated `HolidayService` + timezone-aware `NotificationService`**
  - Include accurate 2026–2027 public holidays for all 16 bundled regions/countries (`CENTRAL-IN`, `TN-IN`, `KA-IN`, `MH-IN`, `DL-IN`, `US`, `GB`, `CA`, `AU`, `DE`, `FR`, `SG`, `AE`, `JP`, `KR`, `MY`), wire `HolidayService`, update `NotificationService` to use `config.timezoneId` and chronometer countdown details.
- [ ] **Step 4: Run test suite**
  - Run: `flutter test test/v2_features_test.dart test/attendance_engine_test.dart`
  - Expected: PASS.

---

### Task 3: `markD` Branding Assets — Android Icons, `sched3` Synth Intro Chime, Native Particle Canvas & Vector Mark

**Files:**
- Modify: `d:\markd\android\app\src\main\AndroidManifest.xml` (`markD` label & widget name)
- Modify: `d:\markd\android\app\src\main\res\mipmap-*\ic_launcher.png` (from `Designs/logo.png`)
- Modify: `d:\markd\android\app\src\main\res\drawable\ic_notification.xml` (monochrome mark from `Designs/mark_vector.svg`)
- Create: `d:\markd\android\app\src\main\res\raw\markd_intro_chime.wav` (synthesized from `Designs/markD Intro.html` `sched3`)
- Modify: `d:\markd\android\app\src\main\kotlin\com\autobunk\seventyfive\MainActivity.kt` (MethodChannel `com.autobunk.seventyfive/audio`)
- Modify: `d:\markd\android\app\src\main\kotlin\com\autobunk\seventyfive\AutoBunkWidgetProvider.kt` & `autobunk_widget.xml`
- Modify: `d:\markd\lib\core\services\widget_sync_service.dart` (`markD` strings)
- Create: `d:\markd\lib\core\services\intro_audio_service.dart`
- Create: `d:\markd\lib\ui\widgets\markd_brand.dart` (`MarkDVectorMark`, `MarkDWordmark`, `MarkDParticleCanvas`, `MarkDIntroOverlay`, `MarkDLoadingIndicator`)
- Test: `d:\markd\test\v2_features_test.dart`

**Interfaces:**
- Produces:
  - `IntroAudioService.playIntroChime()` / `stopIntroChime()` (MethodChannel `'com.autobunk.seventyfive/audio'`, no-ops safely when missing)
  - `MarkDVectorMark({double size})`
  - `MarkDWordmark({double fontSize})`
  - `MarkDIntroOverlay({required VoidCallback onCompleted})` (no Replay button, tap-to-skip, calls `IntroAudioService`)
  - `MarkDLoadingIndicator({double width})` (`T=3.9s` / `HOLD=2.4s` loop from `markD Loadingv1.html`)

- [ ] **Step 1: Write failing widget test for `MarkDIntroOverlay` (verifies `markD` wordmark, NO `Replay` button, tap-to-skip calls `onCompleted`) and `MarkDLoadingIndicator`**
  - Add widget test cases in `test/v2_features_test.dart`.
- [ ] **Step 2: Run test to verify it fails**
  - Run: `flutter test test/v2_features_test.dart`
  - Expected: FAIL (`MarkDIntroOverlay` / `MarkDLoadingIndicator` undefined).
- [ ] **Step 3: Generate mipmap launcher icons from `logo.png` + synthesize `sched3` WAV audio + implement Kotlin audio MethodChannel + `markD` native widget updates + `markd_brand.dart` & `intro_audio_service.dart`**
  - Exact `DOTS` matrix (`676x412`) extracted cleanly from `Designs/markD Intro.html` so intro convergence and `markD Loadingv1` loop match frame-for-frame cleanly at 60–120 FPS without Replay button.
- [ ] **Step 4: Run tests to verify pass**
  - Run: `flutter test test/v2_features_test.dart test/attendance_engine_test.dart`
  - Expected: PASS.

---

### Task 4: In-App Fluid Dynamic Island (`DynamicIslandController` + Morphing `DynamicIslandBanner`)

**Files:**
- Create: `d:\markd\lib\core\providers\dynamic_island_provider.dart`
- Create: `d:\markd\lib\ui\widgets\dynamic_island_banner.dart`
- Modify: `d:\markd\lib\core\providers\attendance_provider.dart` (`clockTickProvider` 5s responsive tick + toast event bridge)
- Modify: `d:\markd\lib\ui\widgets\apple_components.dart` (route `showAppleToast` through Dynamic Island when controller mounted, with fallback)
- Test: `d:\markd\test\v2_features_test.dart`

**Interfaces:**
- Consumes: `appStateProvider`, `clockTickProvider`, `AppStateController` (`setSlotAttendanceStatus`, `getBunkGuardTasks`, `toggleTaskCompleted`)
- Produces:
  - `dynamicIslandProvider` (`NotifierProvider<DynamicIslandController, DynamicIslandPayload>`)
  - `DynamicIslandState`: `priority` (`transient`, `classAlert`, `freeNudge`, `taskDue`, `idle`), `badgeColor` (`safeGreen` / `warnOrange` / `dangerRed` / `inkWhite`), `compactLabel`, `compactTrailing`, `title`, `subtitle`, `actions`
  - `DynamicIslandController.showTransient(...)`, `toggleExpanded()`, `collapse()`, `dismissCurrentAlert()`
  - `DynamicIslandBanner` morphing widget (top notch pill expanding smoothly downward over content, triggering `showBunkGuardDialog` on `Mark Bunked`, flashing 3.5s `Undo` pill, then surfacing next reminder or Standby).

- [ ] **Step 1: Write failing tests for `DynamicIslandController` priority ranking, post-`Bunk` clearing + `Undo`, and `Dismiss` suppression + expand-on-tap widget interaction**
  - Add pure controller tests + widget pump test verifying compact capsule expands smoothly on tap and shows `Mark Bunked` / `Cancel` / `Mark Done` / `Dismiss`.
- [ ] **Step 2: Run test to verify it fails**
  - Run: `flutter test test/v2_features_test.dart`
  - Expected: FAIL (`DynamicIslandController` / `DynamicIslandBanner` undefined).
- [ ] **Step 3: Implement `dynamic_island_provider.dart`, `dynamic_island_banner.dart`, and provider/toast wiring**
- [ ] **Step 4: Run tests to verify pass**
  - Run: `flutter test test/v2_features_test.dart`
  - Expected: PASS.

---

### Task 5: Wire `markD Intro` Overlay, `markD Loadingv1` Loader, Top Dynamic Island Band, Country/Timezone Selectors & Maximum Fluid Animations

**Files:**
- Modify: `d:\markd\lib\main.dart` (non-blocking intro overlay + `MarkDLoadingIndicator` + `'markD'` title)
- Modify: `d:\markd\lib\ui\screens\home_shell.dart` (dedicated frosted top Dynamic Island band adjusting child `MediaQuery` top padding + animated tab transitions)
- Modify: `d:\markd\lib\ui\screens\onboarding_screen.dart` (auto-detected Country/Region + Timezone pickers, `Online Country Search / Sync`, `AnimatedSwitcher` step transitions, `MarkDLoadingIndicator`, `'markD'` wordmark)
- Modify: `d:\markd\lib\ui\screens\settings_screen.dart` (Country/Region picker, `"Sync Latest Online"`, Timezone selector, `MarkDVectorMark` accents)
- Modify: `d:\markd\lib\ui\screens\dashboard_screen.dart` (`MarkDWordmark`, staggered entrance animation, animated linear progress indicators, Dynamic Island toast integration)
- Modify: `d:\markd\lib\ui\screens\calendar_hub_screen.dart` (`AnimatedContainer` calendar cells, spring sheet/dialog transitions)
- Modify: `d:\markd\lib\ui\screens\analytics_screen.dart` (animated KPI reveal + chart transition duration `450ms`)
- Modify: `d:\markd\lib\ui\widgets\apple_components.dart` (`AppleStaggeredItem`, `showAppleDialog`)
- Modify: `d:\markd\test\widget_test.dart` (update `'markd.exe'` → `'markD'`, add test constructor bypass `skipIntro` cleanly in widget tests or skip-on-tap + verify Dynamic Island in `HomeShell`)

**Interfaces:**
- Consumes: `MarkDIntroOverlay`, `MarkDLoadingIndicator`, `MarkDWordmark`, `MarkDVectorMark`, `DynamicIslandBanner`, `HolidayService` country/timezone APIs.
- Produces: Complete fluid `markD v2` application ready for release compilation & emulator inspection.

- [ ] **Step 1: Update `test/widget_test.dart` assertions (`'markD'`, intro/Dynamic Island coverage) and verify RED before UI updates**
  - Run: `flutter test test/widget_test.dart`
  - Expected: FAIL (`find.text('markD')` fails while UI still says `'markd.exe'`).
- [ ] **Step 2: Wire `main.dart`, `HomeShell`, `apple_components.dart`, and all 5 screens (`Onboarding`, `Dashboard`, `Calendar`, `Analytics`, `Settings`)**
- [ ] **Step 3: Run full `flutter analyze`, `flutter test`, and split release APK build (`arm64-v8a < 15 MB`)**
  - Run: `cd d:\markd; flutter analyze; if ($LASTEXITCODE -eq 0) { flutter test }; if ($LASTEXITCODE -eq 0) { flutter build apk --release --split-per-abi }`
  - Expected: `No issues found!`, 100% tests pass, `app-arm64-v8a-release.apk < 15 MB`.
- [ ] **Step 4: Visual + Audio Smoke Check on `markd_phone` emulator**
  - Install `app-x86_64-release.apk`, verify launcher icon, intro without Replay button, `markD Loadingv1`, top Dynamic Island compact & expanded view across tabs, Country/Timezone selectors in Onboarding/Settings, and shut down headless emulator cleanly.
