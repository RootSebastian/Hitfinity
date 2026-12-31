# HITFINITY v2.0

[![Downloads](https://img.shields.io/github/downloads/RootSebastian/Hitfinity/total?label=downloads&labelColor=0A0E08&color=A6F511&style=flat-square)](https://github.com/RootSebastian/Hitfinity/releases)
[![License: MIT](https://img.shields.io/badge/license-MIT-A6F511?labelColor=0A0E08&style=flat-square)](LICENSE)
[![Platform](https://img.shields.io/badge/platform-Android%20%7C%20iOS%20%7C%20Linux-A6F511?labelColor=0A0E08&style=flat-square)](https://github.com/RootSebastian/Hitfinity/releases)
[![Website](https://img.shields.io/badge/website-rootsebastian.github.io%2FHitfinity-A6F511?labelColor=0A0E08&style=flat-square)](https://rootsebastian.github.io/Hitfinity/)

**Train, Compete, Track.** Hitfinity is an open-source, offline-first fitness and athletic performance app for Android, iOS, and Linux — combining strength training, RepDB form demos, live Readiness telemetry, 1v1 Arena friend duels, diet & body weight tracking, and GPS walks in one cohesive system.

<p align="center">
  <a href="https://rootsebastian.github.io/Hitfinity/">
    <img src="site_shots/shot_phone.png" alt="HITFINITY app — summary dashboard" width="240">
  </a>
</p>

<p align="center">
  <a href="https://rootsebastian.github.io/Hitfinity/">rootsebastian.github.io/Hitfinity</a>
</p>

## What's New in v2.0.0

- **Arena (Compete with Friends)** — Earn XP & streak multipliers (`1.0x`–`1.5x`), climb **Bronze → Apex** tiers, unlock badges, hype friends' PR flexes, and launch **7-day 1v1 duels** (Volume War, Streak Survival, Session Sprint, Top Set Showdown).
- **RepDB Form Demos** — 85+ exercises with start/peak WebP illustrations and step-by-step form cues inside the Exercise Library, Plan, and Active Workout screens.
- **Unified Train & Diet Tabs** — **Plan** is integrated directly into **Train** (`Sessions | Plan | Readiness`), **Body Weight** is unified into **Diet**, and **Summary** sits centered in a floating pill dock.
- **Live Readiness & Muscle Freshness** — Banister Fitness-Fatigue Readiness dial (`0–100`) and interactive front/back anatomical muscle freshness map (`HOT` / `RIPE` / `STALE`).
- **Optional Supabase Cloud Sync & Auth** — Email/Password and Google OAuth sign-in with brute-force rate limiting and Row-Level Security (`supabase/schema.sql`), while staying 100% functional offline.
- **Automated CI/CD** — Every push builds and tests APKs; `v*` tags publish signed Android APKs and unsigned iOS IPAs to GitHub Releases.

## Features

- **Train (`Sessions | Plan | Readiness`)** — Active workout logger with rest timer, draft recovery, weekly split planner, and live Fitness-Fatigue readiness.
- **Diet** — Daily calorie & macro rings (`Protein`, `Carbs`, `Fat`), water tracker, 160+ foods (including Indian staples), TDEE diet planner, and body weight trend chart.
- **Summary** — Centered command hub with Day/Week/Month views, segmented rhythm bars, and tappable domain cards.
- **Steps & Marathon** — Hardware step counter, GPS-mapped outdoor walks, treadmill logger, and race countdown cockpit.
- **Arena** — Squad leaderboards, 1v1 duels, live activity feed, and athlete stat cards.
- **Full Theming & Backups** — Light, Dark, and AMOLED modes, custom accent hues, and local JSON database backup/restore.

## Installation

### From GitHub Releases (Android & iOS)

1. Open [Releases](https://github.com/RootSebastian/Hitfinity/releases) and download:
   - **Android**: `app-arm64-v8a-release.apk` (recommended for modern phones), `app-armeabi-v7a-release.apk`, or `app-x86_64-release.apk`.
   - **iOS**: `Hitfinity-ios-unsigned.ipa` (sideload via AltStore, Sideloadly, or `xtool`).
2. Allow installation from unknown sources when prompted and launch.

### From Source (Developers)

Requires the [Flutter SDK](https://docs.flutter.dev/get-started/install) (3.x stable):

```bash
git clone https://github.com/RootSebastian/Hitfinity.git
cd Hitfinity
cp .env.example .env
flutter pub get
flutter run
```

*(Optional)* To enable cloud sync & Email/Google sign-in, paste your Supabase URL and Publishable Key into `.env` and run `supabase/schema.sql` in your Supabase SQL Editor.

Run static analysis and tests:

```bash
flutter analyze
flutter test
```

## Contributing

Contributions are welcome! Please read [CONTRIBUTING.md](CONTRIBUTING.md) before opening a pull request.

## Credits & License

- **MIT License** — see [LICENSE](LICENSE).
- **Exercise data by [RepDB](https://repdb.co)** — 512×512 WebP illustrations and step-by-step form cues (`RepDB/exercise-dataset`).
