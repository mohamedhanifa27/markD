# markD v2 — Design Specification

**Date:** 2026-11-27
**Project:** `markD` (package `com.autobunk.seventyfive`, repo root `d:\markd`)
**Platform:** Android (Flutter 3.x + Native Kotlin AppWidget)

---

## 1. Intent & Why

Evolve `markd.exe` into **markD v2** — a cohesive, Apple-minimalist OLED (`#000000` / `#111113` / `#FFFFFF` / `#A1A1A6` monochrome chrome + `#30D158` Green / `#FF9F0A` Orange / `#FF453A` Red attendance indicators, `80% PixelCode` / `20% Poppins`) attendance & academic command center that:
1. Feels effortless and alive through fluid, interruptible motion across every screen, tab switch, ring, bar, calendar day, modal, and list item.
2. Surfaces timely attendance alerts, active-lecture controls, free-session study nudges, and assignment deadlines through an **in-app spring-morphing Dynamic Island** paired with rich Android heads-up countdown notifications when backgrounded.
3. Unifies branding around the custom **`markD`** monochrome assets from `D:\markd\Designs` (`markD Intro`, `markD Loadingv1`, `logo.png`, `mark_vector.svg`).
4. Expands attendance & holiday tracking globally so students across different countries and timezones get accurate government holidays and correctly timed alerts.

---

## 2. Goals, Non-Goals, & Anti-Goals

### Goals
- **Rebrand `markd.exe` → `markD`** consistently across UI typography (`mark` + bold grey `D`), Android app label, Android notification metadata, launcher icons, Home Screen Widget, and tests.
- **Native Brand Animations:** Play the `markD Intro` spiral particle assembly on launch (no Replay button, tap-anywhere-to-skip, zero blocking of DB initialization) and use `markD Loadingv1` as the looping loader across initial load / busy states.
- **Launcher & Vector Logo Integration:** Generate crisp Android mipmap launcher icons from `D:\markd\Designs\logo.png` and render `D:\markd\Designs\mark_vector.svg` paths natively in Flutter where the emblem mark appears.
- **In-App Fluid Dynamic Island + Rich Heads-Up System Alerts:** Single unified alert/live-status pipeline surfacing active classes, 5-min class countdowns, free-session 48h task nudges, and 48h/24h/2h task reminders with 1-tap `Bunk` / `Cancel` / `Done` / `Dismiss` controls.
- **Global Holidays & Timezones:** Support both offline bundled 2026–2027 holiday packs (15+ countries & Indian states) and optional live sync via `date.nager.at` (100+ countries) with explicit `timezone_id` persisted in SQLite schema `v2` and auto-detected from device timezone.
- **Maximum Fluidity Everywhere:** Spring-physics transitions, staggered entrances, animated gauges/bars/charts/counters, animated tab switches & onboarding steps — all honoring `MediaQuery.disableAnimationsOf(context)`.

### Non-Goals
- No system-wide `SYSTEM_ALERT_WINDOW` floating overlay outside the app (explicitly rejected in favor of Option 1: In-App Dynamic Island + Native Android Heads-Up notifications).
- No embedded `WebView` runtime for HTML splash/loader assets (reduces cold launch speed and bloats APK).
- No change to the core "Auto-Present by Default" math formula, Bunk Guard semantics, or 6-table relational model (only additive migration for `timezone_id`).

### Anti-Goals & Constraints
- **Startup Speed Preserved:** Cold start must stay fast (~1s release); `markD Intro` runs concurrently over non-blocking DB initialization and allows instant tap-to-skip.
- **APK Size Ceiling:** Split `arm64-v8a` release APK remains `< 15 MB`.
- **Palette & Typography Discipline:** Pure Black/White/Grey chrome + Green/Orange/Red indicators only; zero emojis in UI; `80% PixelCode / 20% Poppins`.

---

## 3. Selected Approaches & Trade-Offs

| Area | Selected Approach | Rejected Alternative & Why |
|---|---|---|
| **Intro & Loader (`markD Intro`, `markD Loadingv1`)** | **Native Flutter `CustomPainter` + `Ticker`** translating the exact `676×412` `DOTS` particle coordinates, spiral velocity physics, glow bloom pass, wordmark reveal, and `T=3.9s` loading loop into GPU canvas draws. | Wrapping `HTML` in `webview_flutter`: adds ~500–900ms WebView warmup latency and several MB APK bloat. |
| **Dynamic Island Reminders & Alerts** | **In-App Fluid Dynamic Island Pill (`HomeShell` / `Overlay`) + Android Heads-Up Chronometer Notifications.** | Android `SYSTEM_ALERT_WINDOW` WindowManager overlay: requires intrusive runtime permission and hurts battery. |
| **Multi-Country Holidays & Timezones** | **Hybrid Offline Bundled Pack + Optional `date.nager.at` Live Sync + Explicit `timezone_id` (`DB v2`).** Auto-detects IANA timezone via `FlutterTimezone`, maps to suggested country/region, works 100% offline with optional 100+ country API lookup. | Offline-only pack (too limited internationally) or Online-only API (breaks offline-first guarantee). |

---

## 4. Architecture & Detailed Component Design

### 4.1 Database & Model Migration (`v1 → v2`)
- **`DatabaseHelper` (`lib/core/database/db_helper.dart`):**
  - Bump `_dbVersion` from `1` to `2`.
  - Add `timezone_id TEXT NOT NULL DEFAULT 'Asia/Kolkata'` to `semester_config` in `createSchema`.
  - Add idempotent `onUpgrade(db, oldVersion, newVersion)` running `ALTER TABLE semester_config ADD COLUMN timezone_id TEXT NOT NULL DEFAULT 'Asia/Kolkata'` when `oldVersion < 2` (guarded safely if column already exists).
- **`SemesterConfig` (`lib/core/models/semester_config.dart`):**
  - Add `final String timezoneId;` (default `'Asia/Kolkata'`) to constructor, `fromMap` (null-safe fallback `'Asia/Kolkata'`), `toMap`, and `copyWith`.

### 4.2 Branding & `D:\markd\Designs` Integration
- **App Identity (`markD`):**
  - Update `android:label="markD"` and widget provider label `"markD Live Command"` in `android/app/src/main/AndroidManifest.xml`.
  - Update native widget header `"MARKD // LIVE"` / `"markD"` in `autobunk_widget.xml`, `AutoBunkWidgetProvider.kt`, and `widget_sync_service.dart`.
  - Replace `'markd.exe'` UI strings in `main.dart`, `dashboard_screen.dart`, `onboarding_screen.dart`, `attendance_provider.dart`, and `test/widget_test.dart`.
- **Android Launcher & Notification Icons:**
  - Generate crisp `mdpi` (48px), `hdpi` (72px), `xhdpi` (96px), `xxhdpi` (144px), `xxxhdpi` (192px) `ic_launcher.png` assets from `D:\markd\Designs\logo.png`.
  - Update `res/drawable/ic_notification.xml` with crisp silhouette geometry derived from `D:\markd\Designs\mark_vector.svg`.
- **Flutter Brand Assets & Canvas Primitives (`lib/ui/widgets/markd_brand.dart`):**
  - `MarkDVectorMark`: Native `CustomPainter` faithfully drawing the two normalized SVG `<path>` primitives (`#F7F7F7` primary curve + `#858585` inner ribbon from `mark_vector.svg`).
  - `MarkDWordmark`: Renders **`mark`** (`FontWeight.w400`, `#F4F4F2`) + **`D`** (`FontWeight.w700`, `#8C8C8C`) in `PixelCode`, matching `markD Intro.html`.
  - `MarkDParticleCanvas` & Intro Audio (`MainActivity.kt` + `res/raw/markd_intro_chime.wav`): Reusable `CustomPainter` + `SingleTickerProviderStateMixin` rendering the exact `DOTS` dot-matrix (`676×412` coordinate space, ~500 `(x, y, radius, group)` circles, multi-pass crisp + glow trail composite):
    - `introOnce`: Plays spiral particle convergence (`~2.7s`, fadeout `2.7s–3.0s`) followed by `markD` letterspacing tighten/reveal (`PixelCode`) and monochrome hairline gradient sweep, **with no Replay button**, synchronized with the **3-second `sched3` synth chime** synthesized from `markD Intro.html` (`MainActivity.kt` Android `MediaPlayer` on `STREAM_MUSIC`, skipped silently if `AudioManager.ringerMode != RINGER_MODE_NORMAL` or media volume == `0`, stopping cleanly on tap-anywhere-to-skip). Does NOT block background DB init.
    - `loadingLoop`: Infinite `T = 3.9s` (`HOLD = 2.4s`) assemble/disperse particle loop matching `markD Loadingv1.html` used in `_MinimalBootLoader` and loading states.

### 4.3 Multi-Country & Timezone Holiday Engine
- **`assets/holidays/world_holidays_2026_2027.json`:**
  - Keeps existing Indian sub-regions (`TN-IN`, `KA-IN`, `MH-IN`, `DL-IN`, `CENTRAL-IN`).
  - Adds complete 2026–2027 offline public holidays for: `US` (United States), `GB` (United Kingdom), `CA` (Canada), `AU` (Australia), `DE` (Germany), `FR` (France), `SG` (Singapore), `AE` (UAE), `JP` (Japan), `KR` (South Korea), `MY` (Malaysia), plus country metadata (`countryCode`, `defaultTimezone`, `name`).
  - Keep `indian_holidays_2026_2027.json` asset alias or point `HolidayService` default loader to `world_holidays_2026_2027.json` (while preserving JSON structure compatibility `{ "regions": { "<CODE>": { "name": ..., "holidays": [...] } } }` so all existing unit tests remain valid).
- **`HolidayService` (`lib/core/services/holiday_service.dart`):**
  - Expose curated `supportedRegions` (grouped clearly in pickers: India States + Global Countries) plus optional `fetchAvailableCountriesOnline()` & `preloadHolidaysForRegion(String regionCode, {bool tryOnline = false})`.
  - **[Engineering Call]** Bundled countries load 100% offline/instant during onboarding and region changes (`tryOnline: false`). Automatic online fetch runs only for non-bundled custom ISO-2 country codes or when the user taps **"Sync Latest Online"**, calling `https://date.nager.at/api/v3/PublicHolidays/{2026|2027}/{iso2}` (strict 5s timeout, importing nationwide `global == true` holidays only so foreign regional holidays do not skew local calendars), falling back silently to offline data if unreachable.
  - Provide `detectDeviceRegionAndTimezone()` using `FlutterTimezone.getLocalTimezone()` mapping common IANA zones (e.g. `Asia/Kolkata → TN-IN/CENTRAL-IN`, `America/New_York → US`, `Europe/London → GB`, `Asia/Singapore → SG`, etc.) to pre-fill Onboarding Step 1 automatically.
- **Timezone-Accurate Engine & Alarms (`AutoAttendanceEngine`, `NotificationService`, `AppStateController`):**
  - Helper `AppDateUtils.nowInTimezone(String timezoneId)` (converting `DateTime.now().toUtc()` via `tz.TZDateTime.from(..., tz.getLocation(timezoneId))` safely when `tz` is initialized, falling back to local `DateTime.now()` in tests/pre-init).
  - `NotificationService` schedules all class alerts, free-session nudges, and task reminders in `tz.getLocation(config.timezoneId)` and attaches Android chronometer countdown (`usesChronometer: true`, `chronometerCountDown: true`) on imminent class alerts for richer heads-up visibility.
  - Onboarding Step 1 & Settings include clean searchable/grouped selectors for **Country / Holiday Region** and **Timezone (`IANA`)** (changing region reloads government holidays; changing timezone reschedules alarms & reconciles current day accurately).

### 4.4 In-App Fluid Dynamic Island (`DynamicIslandController` + `DynamicIslandOverlay`)
- **Placement & Layout Coexistence:**
  - **[Settled Call]** `HomeShell` renders a slim dedicated frosted **Dynamic Island top bar** inside the top `SafeArea` (~44dp reserved chrome band positioned via a child `MediaQuery` adjusted top padding so every screen's `AppBar` and body scroll smoothly underneath without any title overlap on any phone screen). The expanded island card floats over content in an `Overlay`/`Stack` layer above `AppBar` and scrolls cleanly back into the notch capsule.
  - `DashboardScreen` keeps its inline `_ActiveSlotBanner` and `_NextDeadlineStrip` alongside the persistent top Dynamic Island so quick-bunk controls remain directly accessible while scrolling Dashboard and every alert remains reachable across Calendar, Analytics, and Settings.
- **State Model (`lib/core/providers/dynamic_island_provider.dart`):**
  - Computes active Dynamic Island state from `appStateProvider`, `clockTickProvider` (updated to tick every `5s` when an imminent alert or active timer is displayed so live seconds/minutes stay smooth without heavy DB work), and transient user events (manual toast overrides like `'Attendance synced'`, 5-min pre-class alert, free-session 48h study nudge, urgent task due <= 2h).
  - Priority & Post-Action Rules **[Engineering Call]**:
    1. **Transient Feedback / Undo Pill** (e.g., `"Marked BUNKED • 54 Left"` with 3.5s `Undo` pill, or action toast confirmation) — auto-clears after timeout.
    2. **Pre-Class Imminent Alert (`<= 5 min` before `start_time`)** or **Active Class Session (`NOW: DBMS`)** showing compact Green/Orange/Red indicator dot + short code + live timer. Once marked `BUNKED` or `CANCELLED`, flashes the brief Transient Undo feedback, then drops out of Priority 2 for that slot so lower-priority urgent task reminders or Idle Standby surface instead.
    3. **Free Session Active with Urgent Task (`<= 48h`)** pulsing gently in Orange.
    4. **Imminent Uncompleted Task Deadline (`<= 2h`)** in Orange/Red.
    5. **Idle Standby Micro-Pill** (compact dark `#0A0A0C` capsule with crisp hairline `#2C2C2E`, tiny `markD` emblem + overall Green/Orange/Red percentage dot, tapping expands full quick-status drawer!).
  - **`Dismiss` Rule:** Tapping `Dismiss` on any active alert collapses the island AND suppresses that alert key `(date, id)` in-memory for the current app session.
- **Morphing UI (`lib/ui/widgets/dynamic_island_banner.dart`):**
  - Smooth spring physics (`AnimatedContainer` / `AnimatedSize` + `AnimatedSwitcher`, `duration: 360ms`, `Curves.easeOutBack` / `easeOutCubic`):
    - **Compact Mode (~184×34 pill):** Monochrome `#0A0A0C` capsule, `1px` subtle white/alpha border, `MarkDVectorMark` mini glyph (or live Red/Green/Orange dot), active code + countdown timer (`4m` / `23m`).
    - **Expanded Mode (~width - 24, rounded `28px` dark frosted sheet card):** Shows full subject/task context, current subject % in Green/Orange/Red, Safe Bunks Left, and tactile action pills (**`Mark Bunked`**, **`Cancel`**, **`Mark Done`**, **`Dismiss`**) wired directly to `AppStateController` + Smart Bunk Guard dialog!

### 4.5 Maximum Fluid Animation Sweep
- **Onboarding Wizard:** `AnimatedSwitcher` horizontal/fade transitions between steps 1–4; animated segmented progress bars; smooth spring entry on newly added subject/timetable cards.
- **Dashboard (`DashboardScreen`):** Staggered fade+slide entrance for Hero & Subject cards on reveal; animated `AttendanceGauge` sweep + interpolated `AnimatedNumeral` counters; animated `LinearProgressIndicator` (`TweenAnimationBuilder<double>`) on every subject card.
- **HomeShell Tabs:** Smooth cross-fade + micro-scale transition (`AnimatedSwitcher`) when switching Command / Calendar / Analytics / Settings tabs cleanly while preserving visited scroll/calendar state.
- **Calendar & Settings:** Smooth `AnimatedContainer` selection morph on calendar cells; spring scale dialogs; smooth `AnimatedCrossFade` / expansion physics for holidays and weekly slot drawers.
- **All screens:** Respect `MediaQuery.disableAnimationsOf(context)` cleanly.

---

## 5. Verification Plan

1. Replace existing `markd.exe` assertions cleanly where renamed to `markD` in `test/widget_test.dart`, and expand unit/widget tests to cover:
   - Schema `v1 → v2` migration preserving existing data & defaulting `timezone_id`.
   - Multi-country offline holiday loading (India states, US, UK, JP, etc.), mocked online API fetch + offline fallback, and timezone-aware date/alarm calculation.
   - `MarkDIntroOverlay` playing without a Replay button and transitioning cleanly to Dashboard / Onboarding.
   - `DynamicIslandBanner` compact render + expand-on-tap showing `Mark Bunked` / quick actions.
2. Run `flutter analyze` (0 issues), `flutter test` (100% pass), and `flutter build apk --release --split-per-abi` confirming `arm64-v8a` `< 15 MB`.
3. Install release APK on `markd_phone`, verify launcher icon, particle intro (no Replay button), particle loader, Dynamic Island expand/collapse, country/timezone picker, and monochrome aesthetic visually via screenshot captures.
