# Hitfinity — UI/UX Redesign & Readiness Fix Handoff

This document summarizes every change made to the **Hitfinity** Flutter codebase during the UI/UX redesign and Readiness calculation fix, so another AI or engineer can immediately understand the current architecture, design tokens, file-by-file modifications, and test setup.

---

## 1. High-Level Goals & Design System

The app was redesigned to remove heavy drop shadows, neon/floating orb chrome, hardcoded dark-only surfaces, emoji/promotional copy, and layout overlap, replacing them with a theme-adaptive, hairline-structured UI across **Dark**, **AMOLED**, and **Light** modes (plus runtime custom accent hue shifting via `HitSettings.I.accentColor`).

### Key Architectural Decisions
- **Runtime `HitPalette` ThemeExtension** (`lib/theme/app_theme.dart`):
  - Every widget/screen reads theme-resolved tokens via `AppTheme.paletteOf(context)` (or helpers `bgOf`, `bgDeepOf`, `surfaceOf`, `surfaceAltOf`, `trackOf`, `textOf`, `mutedOf`, `hairlineOf`, `accentOf`, `accentTextOf`, `onAccentOf`, `mintOf`, `skyOf`, `coralOf`, `sunOf`).
  - `accentText` automatically darkens bright accents (such as default lime `#A6F511`) on Light mode (`_readableAccentLight`) so colored labels and icons keep accessible contrast against light paper (`#F1F4E9`).
  - Static compatibility getters (`AppTheme.canvas`, `AppTheme.surface`, `AppTheme.lime`, etc.) remain intact so `test/widget_test.dart` and legacy references continue to work.
- **Docked Navigation (`HitBottomNav`)** (`lib/screens/shell_screen.dart`, `lib/widgets/hit_widgets.dart`):
  - Replaced the protruding center FAB (`_CenterFab`) and `extendBody: true` floating pill dock with a clean, `SafeArea`-aware docked 5-tab bar (`Train`, `Plan`, `Summary`, `Body`, `Steps`) so list content is never obscured behind floating chrome.
  - Wide layouts (`width >= 700`) use a matching `NavigationRail` themed with `HitPalette`.
- **Subtle Surfaces & Motion**:
  - `GlassCard` (`lib/theme/glass_card.dart`) uses `1px` `pal.hairline` borders (tinted on `glow: true`), `InkWell` ripples when `onTap != null`, and no dark-mode drop shadows.
  - `AuroraBackground` (`lib/theme/aurora_background.dart`) renders a static, subtle radial top-edge wash (`_SubtleHeaderWashPainter`) when `HitSettings.I.aurora` is enabled instead of a 30-second animated multi-blob painter.

---

## 2. File-by-File Changelog

### Entry Point & Database
- **`lib/main.dart`**
  - Moved `GoogleFonts.config.allowRuntimeFetching = true` into `main()` instead of setting it inside `AppTheme.dark()` / `AppTheme.light()`, allowing widget tests to disable runtime font fetching cleanly.
- **`lib/database/app_database.dart`**
  - Added `Stream<List<ScheduledExerciseRow>> watchAllScheduled()` so `PlanScreen` can mark all days of the week that have scheduled exercises.

### Theme & Core Surface Components
- **`lib/theme/app_theme.dart`**
  - Added `@immutable class HitPalette extends ThemeExtension<HitPalette>` with `copyWith` and `lerp`.
  - Added `_darkPalette({required bool amoled})`, `_lightPalette()`, `_readableAccentLight(Color)`, and shared `_buildTheme(...)`.
  - Completed `AppTheme.light()` with full `appBarTheme`, `cardTheme`, `filledButtonTheme`, `outlinedButtonTheme`, `textButtonTheme`, `chipTheme`, `inputDecorationTheme`, `dialogTheme`, `bottomSheetTheme`, `progressIndicatorTheme`, `dividerTheme`, `listTileTheme`, `snackBarTheme`, `switchTheme`, `sliderTheme`, and `popupMenuTheme`.
  - Added `@visibleForTesting static bool skipGoogleFonts = false;` to prevent `google_fonts` network/asset errors in headless `flutter test` runs.
- **`lib/theme/glass_card.dart`**
  - Updated to use `AppTheme.paletteOf(context)`, `Material` + `InkWell` tap handling, and `1px` hairline borders.
- **`lib/theme/aurora_background.dart`**
  - Replaced stateful 30-second `AnimationController` + 3-blob `_AmbientPainter` with a stateless `CustomPaint` (`_SubtleHeaderWashPainter`) reading `HitSettings.I.aurora` and `HitPalette`.

### Shared Widgets
- **`lib/widgets/hit_widgets.dart`**
  - `GreetingHeader`: Removed waving-hand emoji, replaced circular gradient avatar with a clean rounded-square monogram/bolt tile, and switched settings icon to `Icons.tune_rounded`.
  - `ChallengeBanner`: Redesigned from bright full-gradient banner into a hairline card with pill eyebrow badge, clean title/subtitle, compact CTA pill, and `GradientBar`.
  - `WeekStrip`: Updated day chips to rounded-square `HitPalette` containers with tabular day numbers and `accentText` activity dots.
  - `StatTile`: Re-laid out into compact header row (icon + label) above tabular numeric value so labels remain legible across narrow widths.
  - `SegmentSwitch`, `HitChip`, `GradientBar`, `GlowRing` (`_RingPainter`), `SectionHeader`, `ScreenTitle`: Updated all colors, borders, radii, and typography to `HitPalette`.
  - `HitBottomNav`: Removed `_CenterFab`, added bottom `SafeArea` padding, pill active indicator (`pal.accent` at low alpha), and `activeIcon` support on `HitNavItem`.
- **`lib/widgets/section_header.dart`**, **`lib/widgets/stat_card.dart`**, **`lib/widgets/primary_button.dart`**
  - Migrated all hardcoded dark theme colors/gradients to `AppTheme.paletteOf(context)`.
- **`lib/widgets/exercise_tile.dart`**, **`lib/widgets/exercise_library.dart`**
  - Updated search field, horizontal muscle-group filter pills (color dot + label), group headers, and exercise rows to use `HitPalette` and clean hairline borders.

### Screens
- **`lib/screens/shell_screen.dart`**
  - Updated `_items` icons (using `Icons.grid_view_outlined` / `Icons.grid_view_rounded` for Summary), removed `extendBody: true` and `centerIndex`, and styled `NavigationRail` via `HitPalette`.
- **`lib/screens/summary_screen.dart`**
  - Replaced the static challenge snackbar banner with `_buildRhythmBanner()` showing live streak (`_currentStreak`) / weekly or monthly workout progress and jumping directly to the Train tab.
  - Removed redundant top `StatTile` strip that duplicated the cards directly below it.
  - Made `Training`, `Movement`, `Nutrition`, and `Body` summary cards tappable to open their corresponding tabs (`onOpenTab`).
  - Replaced `JUMP TO` action strip and updated Day/Week/Month calorie bar charts (`fl_chart`) with theme-aware tooltip backgrounds (`pal.surfaceAlt`) and colors.
- **`lib/screens/home_screen.dart` (Train Tab)**
  - Added a `SegmentSwitch` (`Sessions` | `Readiness`) at the top so workout history, active draft recovery (`_ResumeCard`), `Start Workout` CTA, and today's scheduled split (`_TodaySplitBanner`) are immediately accessible without scrolling past 6 readiness cards.
  - Added `_ReadinessLinkCard` that switches to the `Readiness` segment.
  - Updated `_WeekSummaryBar` and `_SessionCard` to `HitPalette`.
- **`lib/screens/readiness_screen.dart` (Readiness Dashboard & Fixes)**
  - **Live calculation fix**:
    - Changed `_loadSeries` so the 42-day trailing load window includes **today** (`_todayStart`) rather than ending yesterday. Previously, workouts logged today did not enter `_loadSeries`, causing `FITNESS 21D` and `FATIGUE 7D` to read `0.0t`, the chart to stay flat, and `_readiness` to stay `CALIBRATING`.
    - Updated `_emaSeries` to skip leading zero days before the first active day and apply finite-history EMA bias correction (`1 - (1 - a)^k`), so day-1 and early-week sessions immediately produce valid Fitness, Fatigue, Form, Readiness score, and chart curves.
  - **UI & layout fixes**:
    - Migrated all UI, `_DialPainter`, and `_BodyMapPainter` colors to `HitPalette`.
    - Adjusted dial card height (`164`) and `_DialPainter` radius (`math.min(w * 0.40, h * 0.78)`) so the arc/ticks/bead are never clipped.
    - Shortened load stat tile labels from `LOAD 7D` / `LOAD 28D` / `SESSIONS 7D` to `7D LOAD` / `28D LOAD` / `SESSIONS` to prevent `SESSION...` truncation.
    - Fixed `FITNESS VS FATIGUE` bottom axis (`interval: 1` with explicit tick filter `(i % 7 == 0 && i < _chartDays - 4) || i == _chartDays - 1`) so day 28 and day 29 (`7 DEC` / `8 DEC`) never overlap on the right edge, and lowered chart `maxY` minimum floor to `400.0`.
    - Made the formula explanation card (`_buildMathCard`) collapsible (`_showMath`).
    - Added optional `database`, `workoutsStream`, and `weightsStream` constructor parameters on `ReadinessScreen` for clean widget testing.
- **`lib/screens/plan_screen.dart`**
  - Subscribed to `watchAllScheduled()` so the 7-day selector strip displays indicator dots on every day that has exercises planned.
  - Improved day header with inline `Add` / `Edit` button, cleaned up exercise picker bottom sheet with live `StreamBuilder` checkmarks, added explicit remove icon button on `_buildPlanRow`, and restyled `_buildRaceCard` with `COCKPIT` pill link.
  - Imported `../models/models.dart` for `ExerciseTypeX.label`.
- **`lib/screens/active_workout_screen.dart`**
  - Replaced the bright full-gradient timer block with a hairline `_buildSessionHud` card displaying `ELAPSED` time, a live tappable `REST` timer chip (tracking time since the last set was logged), and a 4-column stat strip (`SETS`, `EXERCISES`, `REPS`, `TOP`).
  - Replaced the basic set-logging `AlertDialog` with a full modal bottom sheet (`_showLogSetSheet`) featuring `-1 / +1` rep stepper buttons, quick rep preset chips (`5, 8, 10, 12, 15`), and `-2.5 / +2.5 kg` weight steppers.
- **`lib/screens/body_weight_screen.dart`**
  - Migrated Weight and Diet subviews, weight trend `LineChart`, food picker bottom sheet, amount/quick-add/goals dialogs, macro progress bars, and `GlowRing` calorie card to `HitPalette`.
- **`lib/screens/diet_planner_screen.dart`**
  - Migrated expandable Diet Planner (`DietPlannerSection`), sex/activity/goal selectors, target summary, macro breakdown, and sample meal cards to `HitPalette`.
- **`lib/screens/steps_screen.dart`**
  - Added a `SegmentSwitch` (`Today` | `Marathon`) so daily steps, `Start a walk`, race preview card, and recent walks are accessible without a long scroll.
  - Migrated step hero card, sensor permission card, goal slider dialog, and walk history cards to `HitPalette`.
- **`lib/screens/marathon_screen.dart`**
  - Migrated race countdown, even-split pace table, Riegel predictions, training base stats, phase checklist, and `showRaceSetupSheet` (`_RaceSheet`) to `HitPalette`.
- **`lib/screens/walk_screen.dart`**
  - Replaced mode cards with `SegmentSwitch` (`GPS Outdoor` | `Treadmill`), moved live metrics into a hairline `GlassCard` HUD, updated OpenStreetMap route/dot/recenter controls to `HitPalette`, and unified Start/Pause/Resume/Finish controls.
- **`lib/screens/settings_screen.dart`**
  - Grouped related settings into clean hairline cards (`APPEARANCE` theme selector + custom accent row + `Ambient wash` & `Haptics` toggles; `DATA & UPDATES`; `ABOUT`).
  - Re-styled `_ModePreview` thumbnails and `_AccentPickerSheet` sliders/presets with `HitPalette`.
- **`lib/screens/backup_screen.dart`**
  - Migrated intro card, last-backup status tile, export/restore grouped card, and confirmation/busy dialogs to `HitPalette`.

### Tests
- **`test/widget_test.dart`**
  - Configured `GoogleFonts.config.allowRuntimeFetching = false` and `AppTheme.skipGoogleFonts = true` in `setUpAll`.
  - Added tests covering:
    - `AppTheme.dark()`, `AppTheme.dark(amoled: true)`, and `AppTheme.light()` `HitPalette` extensions and light-mode `accentText` contrast.
    - `GreetingHeader` clean salutation (no emoji).
    - `HitBottomNav` tab switching in light mode.
    - `SegmentSwitch` interaction.
    - `ReadinessScreen` live score calculation (`4.5t` workout logged today -> score `50` / `STEADY`, `CALIBRATING` absent, `SESSIONS` label intact).

---

## 3. Unchanged / Pre-Existing Working Tree Context

Note that before this redesign began, the working tree already contained untracked feature files and dependencies (`lib/screens/backup_screen.dart`, `lib/screens/diet_planner_screen.dart`, `lib/screens/marathon_screen.dart`, `lib/screens/readiness_screen.dart`, `lib/services/backup_service.dart`, `lib/services/step_tracker.dart`, `test/backup_service_test.dart`, `test/backup_format_test.dart`, `pubspec.yaml`, etc.).
- **Not modified in this redesign**: `lib/services/backup_service.dart`, `lib/services/step_tracker.dart`, `lib/services/hit_settings.dart` (relative to pre-session state), `lib/services/secure_launcher.dart`, `lib/services/update_checker.dart`, `lib/data/*`, `lib/models/*`.

---

## 4. Verification Status

Last verified with:
- `/home/sebastian/development/flutter/bin/flutter analyze` -> **No issues found**
- `/home/sebastian/development/flutter/bin/flutter test` -> **All 22 tests passed** (`backup_service_test.dart`, `backup_format_test.dart`, `widget_test.dart`)
