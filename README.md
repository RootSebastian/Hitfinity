# Hitfinity

<p align="center">
  <img src="assets/icon.png" alt="Hitfinity logo" width="128" />
</p>

<h2 align="center">The athletic performance tracker built for lifters who want to own their data and outlift their squad.</h2>

<p align="center">
Log every set with 85+ RepDB form demos. Track live Banister Readiness. Compete in 1v1 Arena duels.<br/>
No subscriptions. No advertisements. Zero telemetry. Offline-first.<br/>
Built with Flutter and Drift SQLite for Android, iOS, and Linux, with optional Supabase cloud sync.
</p>

<p align="center">
  <a href="https://github.com/RootSebastian/Hitfinity/releases"><img src="https://img.shields.io/badge/Download%20for%20Android%2C%20iOS%20%26%20Linux-A6F511?style=for-the-badge&labelColor=0A0E08" alt="Download" /></a>
  <a href="https://rootsebastian.github.io/Hitfinity/"><img src="https://img.shields.io/badge/Website-rootsebastian.github.io%2FHitfinity-34E5B0?style=for-the-badge&labelColor=0A0E08" alt="Website" /></a>
</p>

<p align="center">
  <img src="site_shots/shot_phone.png" alt="Hitfinity App Dashboard" width="280" />
  <img src="site_shots/shot_website.png" alt="Hitfinity Website" width="540" />
</p>

<p align="center">
  <a href="https://github.com/RootSebastian/Hitfinity/releases"><img src="https://img.shields.io/badge/platform-Android%20%7C%20iOS%20%7C%20Linux-A6F511?style=flat-square&labelColor=0A0E08" alt="Platform" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-A6F511?style=flat-square&labelColor=0A0E08" alt="License" /></a>
  <a href="https://flutter.dev"><img src="https://img.shields.io/badge/Flutter-3.47.5-02569B?style=flat-square&logo=flutter&logoColor=white" alt="Flutter" /></a>
  <a href="https://supabase.com"><img src="https://img.shields.io/badge/Supabase-Optional%20Sync-3ECF8E?style=flat-square&logo=supabase&logoColor=white" alt="Supabase" /></a>
  <a href="https://github.com/RootSebastian/Hitfinity/stargazers"><img src="https://img.shields.io/github/stars/RootSebastian/Hitfinity?style=flat-square&color=A6F511&labelColor=0A0E08" alt="Stars" /></a>
  <a href="https://github.com/RootSebastian/Hitfinity/releases"><img src="https://img.shields.io/github/downloads/RootSebastian/Hitfinity/total?style=flat-square&color=A6F511&labelColor=0A0E08" alt="Downloads" /></a>
</p>

<p align="center">
  <strong><a href="https://github.com/RootSebastian/Hitfinity/releases">Download Releases</a></strong> |
  <strong><a href="#building-from-source">Build from Source</a></strong> |
  <strong><a href="CONTRIBUTING.md">Contribute</a></strong> |
  <strong><a href="https://github.com/RootSebastian/Hitfinity/issues">Report an Issue</a></strong> |
  <strong><a href="#privacy-and-data">Privacy &amp; Data</a></strong>
</p>

---

## Why Hitfinity?

Hitfinity is a fast, offline-first gym, readiness, diet, and social competition tracker built with Flutter and Drift SQLite. Every workout, set, meal, weight log, and GPS walk lives locally on your device so it stays instant inside any basement gym with zero signal — and when you want to compete with friends, optional Supabase Auth &amp; sync powers leaderboards, streaks, and 7-day 1v1 duels.

---

## Core Features

### Train (`Sessions | Plan | Readiness`)
- Guided active workout logger with live elapsed clock, automatic rest timer, and mid-session draft recovery if the app closes.
- Integrated **Weekly Split Plan** tab directly inside Train so your day-by-day exercises sit one tap away from your session.
- **85+ RepDB Form Demos**: tap play in the Exercise Library, Plan, or Active Workout header to view cached Start/Peak WebP illustrations and step-by-step form cues.

### Live Readiness &amp; Anatomical Muscle Map
- Real-time **Banister Fitness-Fatigue Readiness** dial (`0–100`) calculated directly from your logged SQLite training volume.
- Interactive front and back écorché muscle freshness map highlighting **Hot**, **Ripe**, **Stale**, and **Untrained** muscle groups with target lock-in sheets.

### Arena: Squad Leaderboards, Cloud Duels &amp; QR Invites
- Earn **XP** and streak multipliers (`1.0x` to `1.5x`) from logged sessions, tonnage, streaks, PRs, and duel wins.
- Climb **Bronze → Silver → Gold → Platinum → Diamond → Apex** rank tiers and unlock badges (`First Blood`, `7-Day Iron`, `10t Club`, `Heavy Metal`, `PR Hunter`, `Arena Duelist`).
- **Full Cloud Sync for Duels &amp; Feed**: `profiles`, `friendships`, `duels`, `workout_posts`, and `post_hypes` sync with Supabase so friends see your PRs, hype reactions, and live 7-day 1v1 duels (*7-Day Volume War*, *Streak Survival*, *Session Sprint*, *Top Set Showdown*).
- **Invite Link &amp; Scannable QR Code**: Share `https://rootsebastian.github.io/Hitfinity/?add=@handle` or scan a friend's in-app QR code to connect in seconds.
- **Demo Squad Toggle**: Keeps demo rivals active for solo motivation and auto-hides them once real gym friends join (toggleable anytime in *Arena → Squad*).

### Unified Diet &amp; Body Weight
- Track daily calories, macros (`Protein`, `Carbs`, `Fat`), and hydration goals in one unified **Diet** tab.
- Built-in **160+ food catalog** (covering Indian staples alongside western basics) and a TDEE-based diet planner.
- Integrated **Body Weight** quick-log bar, trend chart, and entry history right below your daily nutrition.

### Steps, Outdoor GPS Walks &amp; Marathon Cockpit
- Hardware pedometer step tracking with daily goals and treadmill logging.
- Live GPS route recording on OpenStreetMap (`flutter_map`) with distance, pace, and background location tracking.
- **Marathon** race countdown cockpit with training phases (`BASE`, `PEAK`, `TAPER`, `RACE WEEK`).

### Security, Account Deletion, Theming &amp; Backups
- **Light, Dark, and AMOLED** themes with runtime custom accent hues and `Barlow Condensed` + `Barlow` typography.
- **Email/Password &amp; Google OAuth** via Supabase with persistent exponential-backoff brute-force rate limiting, action throttling, input sanitization, and Row-Level Security (`supabase/schema.sql`).
- **Delete Cloud &amp; Arena Data**: One-tap account &amp; cloud data wipe under *Settings → Account*.
- One-tap local JSON **Backup &amp; Restore** with SHA-256 envelope integrity checks (`hitfinity-backup-*.json`).

---

## Installation

Download ready-to-run builds from the **[Releases](https://github.com/RootSebastian/Hitfinity/releases)** page.

### Android

- **`app-arm64-v8a-release.apk`** *(Recommended)*: For modern 64-bit Android phones.
- **`app-armeabi-v7a-release.apk`**: For older 32-bit Android devices.
- **`app-x86_64-release.apk`**: For emulators and x64 Chromebooks.
- **`app-release.apk`**: Universal APK compatible with all ABIs.

Open the downloaded APK on your phone, allow installs from unknown sources when prompted, and launch. Upgrading from `v1.x` preserves all existing local data.

### iOS

1. Download **`Hitfinity-ios-unsigned.ipa`** from [Releases](https://github.com/RootSebastian/Hitfinity/releases).
2. Sideload onto your iPhone using **AltStore**, **Sideloadly**, or **`xtool`**.
3. Enable **Developer Mode** and trust your development certificate under *Settings → General → VPN &amp; Device Management*.

---

## Building from Source

### Prerequisites

- **Flutter SDK** `3.47.5` (stable channel)
- **Android SDK / Xcode** (for mobile targets) or **Linux toolchain**

### Step-by-Step Instructions

1. **Clone the repository**:
   ```bash
   git clone https://github.com/RootSebastian/Hitfinity.git
   cd Hitfinity
   ```

2. **Create `.env` from the template** (works offline immediately with blank values, or fill in your Supabase URL &amp; Publishable Key for cloud sync):
   ```bash
   cp .env.example .env
   ```

3. *(Optional)* **Set up Supabase**:
   - Run [supabase/schema.sql](supabase/schema.sql) in your Supabase SQL Editor.
   - Add `io.supabase.hitfinity://login-callback/` under *Authentication → URL Configuration → Redirect URLs* for Google Sign-In.

4. **Install dependencies and run**:
   ```bash
   flutter pub get
   flutter run
   ```

5. **Run static analysis and tests**:
   ```bash
   flutter analyze --no-fatal-infos
   flutter test
   ```

---

## Tech Stack

### Architecture Overview

| Layer | Technology | Details &amp; Purpose |
|---|---|---|
| **UI Framework** | Flutter `3.47.5` (Dart `3.13`) | Single codebase targeting Android, iOS, and Linux with Material 3 + custom `HitPalette` extension |
| **Typography &amp; Visuals** | `google_fonts` (`Barlow Condensed`, `Barlow`) + `fl_chart` | Condensed athletic headings, tabular figures, and interactive Readiness/Weight/Nutrition charts |
| **Local Database** | Drift (`drift` + `drift_flutter` SQLite) | Reactive SQLite streams across workouts, sets, scheduled splits, walks, weights, food, and water |
| **Exercise Media** | `RepDB/exercise-dataset` + `cached_network_image` | 85+ pre-mapped 512×512 WebP Start/Peak form illustrations with memory &amp; disk caching |
| **Cloud Auth &amp; Sync** | `supabase_flutter` + `flutter_dotenv` | Optional Email/Password &amp; Google OAuth sign-in, `profiles`, `friendships`, `duels`, and RLS policies |
| **Security &amp; Hardening** | `RateLimiter`, `ActionThrottle`, `InputSanitizer`, `SecureLauncher` | Exponential-backoff login lockout, API cooldowns, input sanitization, and HTTPS host allowlisting |
| **Maps &amp; Sensors** | `flutter_map`, `geolocator`, `pedometer` | OpenStreetMap route rendering, GPS walk tracking, and hardware step counting |
| **Backups &amp; Updates** | `crypto`, `file_picker`, `share_plus` | Checksum-verified local JSON database backups and GitHub Releases in-app update checks |
| **CI/CD** | GitHub Actions (`ci.yml`, `release.yml`) | Automated `flutter analyze`, `flutter test`, split-ABI Android APKs, and macOS iOS `.ipa` packaging |

---

## Privacy and Data

All workouts, sets, body-weight logs, food entries, walks, and plans are stored locally on your device in SQLite. Hitfinity includes zero ad SDKs and zero third-party analytics. Network calls are made only when you enable Supabase Arena sync, load RepDB exercise illustrations, fetch OpenStreetMap tiles, or check GitHub Releases for app updates.

---

## Credits &amp; License

- **MIT License** — see [LICENSE](LICENSE).
- **Exercise data by [RepDB](https://repdb.co)** — 512×512 WebP illustrations and step-by-step form cues (`RepDB/exercise-dataset`).
