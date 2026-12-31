# Contributing to Hitfinity

Thank you for helping improve **Hitfinity**! Whether you are fixing a bug, refining UI/UX, adding exercises/foods, or hardening security, these guidelines keep contributions fast and clean.

## Getting Started

1. **Fork & clone** the repository:
   ```bash
   git clone https://github.com/<your-username>/Hitfinity.git
   cd Hitfinity
   ```
2. **Create a `.env` file** from the template (never commit `.env` or secret keys):
   ```bash
   cp .env.example .env
   ```
3. **Install dependencies & verify**:
   ```bash
   flutter pub get
   flutter analyze
   flutter test
   ```

## Database & Code Generation

- Local persistence uses **Drift (SQLite)** in `lib/database/app_database.dart`.
- If you modify tables or queries in `app_database.dart`, regenerate `app_database.g.dart`:
  ```bash
  dart run build_runner build --delete-conflicting-outputs
  ```

## UI & Code Standards

- Use `AppTheme.paletteOf(context)` (`HitPalette`) for all colors so **Light**, **Dark**, and **AMOLED** modes work consistently.
- Keep build methods lean, prefer `const` constructors, and use `ListView.builder` for long lists.
- Never hardcode API keys or secrets; never include `SUPABASE_SECRET_KEY` in `.env` (it is bundled as an asset).

## Pull Request Checklist

1. Run `flutter analyze` with **0 issues**.
2. Run `flutter test` and ensure **all tests pass** (add a focused test for any new logic or bug fix).
3. Keep PRs focused on a single concern and describe what changed and how it was tested.
