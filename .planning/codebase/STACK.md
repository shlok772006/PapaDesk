---
last_mapped_commit: a259f946a2a58e7d701a81d4f39e78187196cd5e
last_mapped_at: 2026-12-20
---
# Technology Stack

**Analysis Date:** 2026-12-20

## Languages

**Primary:**

- Dart `^3.11.3` (SDK installed: `3.11.3` stable on `windows_x64`) - Application logic, UI, models, repositories, providers, utilities (`lib/**/*.dart`, `test/**/*.dart`)

**Secondary:**

- Kotlin (via Gradle plugin `2.2.20`) - Android entry point (`android/app/src/main/kotlin/com/papadesk/papadesk/MainActivity.kt`) and Kotlin DSL build scripts (`android/build.gradle.kts`, `android/settings.gradle.kts`, `android/app/build.gradle.kts`)
- HTML/CSS/JavaScript - Web shell and bootstrap (`web/index.html`, `web/manifest.json`)
- JSON/YAML - Package, Firebase, and analyzer configuration (`pubspec.yaml`, `firebase.json`, `.firebaserc`, `firestore.indexes.json`, `analysis_options.yaml`)

## Runtime

**Environment:**

- Flutter `3.41.5` (channel `stable`, framework revision `2c9eb20739dfec95e2c74bd3dfa4601b0a8a36aa`, engine revision `052f31d115`, DevTools `2.54.2`)
- Target platforms configured in `lib/firebase_options.dart` and `.metadata`:
  - Android (`android/`) — application ID / namespace `com.papadesk.papadesk`, Java 17 source/target compatibility, Kotlin JVM target `17`
  - Web (`web/`) — standalone PWA manifest (`web/manifest.json`), `flutter_bootstrap.js` loader (`web/index.html`)
- `pubspec.lock` SDK constraints:
  - Dart: `>=3.11.3 <4.0.0`
  - Flutter: `>=3.38.4`
- `pubspec.yaml` SDK constraint: `^3.11.3`
- Package version: `1.0.0+1` (`publish_to: 'none'`)

**Package Manager:**

- Pub (Dart/Flutter package manager)
- Lockfile: `pubspec.lock` (present)

## Frameworks

**Core:**

- Flutter Material 3 (`useMaterial3: true` in `lib/main.dart`) - Cross-platform UI framework with custom light and dark themes
- `flutter_riverpod` (`^3.3.2`, locked `3.3.2`) - State management and dependency injection (`ProviderScope`, `Provider`, `StreamProvider`, `FutureProvider`, `NotifierProvider`)

**Testing:**

- `flutter_test` (Flutter SDK) - Widget/unit testing framework (`test/widget_test.dart`)

**Build / Static Analysis:**

- `flutter_lints` (`^6.0.0`, locked `6.0.0`) - Lint ruleset included via `analysis_options.yaml` (`include: package:flutter_lints/flutter.yaml`)
- Gradle `8.14` (`android/gradle/wrapper/gradle-wrapper.properties`)
- Android Gradle Plugin `8.11.1` (`android/settings.gradle.kts`)
- Google Services Gradle Plugin `4.4.2` (`android/settings.gradle.kts`, applied in `android/app/build.gradle.kts`)

## Key Dependencies

All direct dependencies from `pubspec.yaml` with locked versions from `pubspec.lock`:

**Firebase & Backend:**

- `firebase_core` (`^4.11.0`, locked `4.11.0`) - Firebase initialization across Android and Web (`lib/main.dart`, `lib/firebase_options.dart`)
- `cloud_firestore` (`^6.6.0`, locked `6.6.0`) - Offline-first NoSQL database with unlimited persistence cache (`lib/main.dart`, `lib/models/*.dart`, `lib/repositories/*.dart`, `lib/utils/offline_extension.dart`)
- `firebase_auth` (`^6.5.4`, locked `6.5.4`) - Authentication state and `createdBy` UID tracking (`lib/providers/auth_providers.dart`, `lib/providers/repository_providers.dart`, `lib/screens/home_shell.dart`, `lib/screens/settings/settings_screen.dart`, `lib/screens/onboarding/onboarding_overlay.dart`)
- `firebase_crashlytics` (`^5.2.4`, locked `5.2.4`) - Crash reporting wired on non-web targets (`lib/main.dart`)

**State Management & UI:**

- `flutter_riverpod` (`^3.3.2`, locked `3.3.2`) - Reactive state and repository providers (`lib/providers/*.dart`)
- `cupertino_icons` (`^1.0.8`, locked `1.0.9`) - Default icon set

**Formatting & Document Generation:**

- `intl` (`^0.20.3`, locked `0.20.3`) - Indian currency (`en_IN`) and date/time formatting across screens and export helpers
- `pdf` (`^3.11.0`, locked `3.12.0`) - PDF generation for invoices, purchase bills, and account statements (`lib/utils/invoice_helper.dart`)
- `printing` (`^5.13.0`, locked `5.14.3`) - PDF preview/printing UI (`lib/screens/sales/sales_screen.dart`, `lib/screens/purchases/purchases_screen.dart`, `lib/screens/ledger/customer_detail_screen.dart`, `lib/screens/ledger/supplier_detail_screen.dart`)
- `excel` (`^4.0.6`, locked `4.0.6`) - Multi-sheet `.xlsx` monthly business data export (`lib/utils/excel_export_helper.dart`)

**Device, Files & Sharing:**

- `image_picker` (`^1.2.3`, locked `1.2.3`) - Gallery image picker compressed to base64 Data URLs (`lib/utils/image_picker_helper.dart`)
- `share_plus` (`^10.1.0`, locked `10.1.4`) - System share sheet for text receipts, JSON backups, and `.xlsx` exports (`lib/utils/invoice_helper.dart`, `lib/utils/backup_helper.dart`, `lib/utils/excel_export_helper.dart`)
- `file_picker` (`^8.1.5`, locked `8.3.7`) - Picking `.json` backup files for restore (`lib/utils/backup_helper.dart`, `lib/screens/settings/settings_screen.dart`)
- `path_provider` (`^2.1.5`, locked `2.1.6`) - Temporary directory resolution for backup and Excel export files (`lib/utils/backup_helper.dart`, `lib/utils/excel_export_helper.dart`)

## Notable Dev Dependencies

- `flutter_test` (Flutter SDK)
- `flutter_lints` (`^6.0.0`, locked `6.0.0`)

## Configuration Files

**Flutter & Dart:**

- `pubspec.yaml` - Package manifest, SDK constraints, dependencies, `uses-material-design: true`
- `pubspec.lock` - Locked dependency graph and resolved SDK bounds
- `analysis_options.yaml` - Standard `flutter_lints` rules (no custom overrides uncommented)
- `.metadata` - Flutter project metadata (`root` and `web` migration entries)

**Firebase:**

- `firebase.json` - Firestore `(default)` database in `asia-south1`, referencing `firestore.rules` and `firestore.indexes.json`; Auth `emailPassword` provider enabled
- `.firebaserc` - Empty project alias mapping (`projects: {}`, `targets: {}`, `etags: {}`)
- `firestore.rules` - Current dev rules allowing open read/write (`allow read, write: if true;`)
- `firestore.indexes.json` - No composite indexes or field overrides defined yet (`indexes: []`, `fieldOverrides: []`)
- `lib/firebase_options.dart` - Generated/configured `FirebaseOptions` for `web` and `android`
- `android/app/google-services.json` - Android Google Services config for `com.papadesk.papadesk`

**Android:**

- `android/settings.gradle.kts` - Plugin versions (Flutter plugin loader `1.0.0`, AGP `8.11.1`, Kotlin `2.2.20`, Google Services `4.4.2`)
- `android/build.gradle.kts` - Shared repositories (`google()`, `mavenCentral()`) and custom `build/` output directory
- `android/app/build.gradle.kts` - Uses `flutter.compileSdkVersion`, `flutter.ndkVersion`, `flutter.minSdkVersion`, `flutter.targetSdkVersion`, `flutter.versionCode`, `flutter.versionName`; Java/Kotlin target `17`; release build currently signed with `debug` signing config
- `android/gradle/wrapper/gradle-wrapper.properties` - Gradle `8.14-all`
- `android/app/src/main/AndroidManifest.xml` - App launcher config and `ACTION_PROCESS_TEXT` query intent
- `android/app/src/debug/AndroidManifest.xml` / `android/app/src/profile/AndroidManifest.xml` - `INTERNET` permission for dev/profile tooling

**Web:**

- `web/index.html` - Entry HTML with `<div id="recaptcha-container">` (for Firebase Auth reCAPTCHA on web) and `flutter_bootstrap.js`
- `web/manifest.json` - PWA metadata (`name: "papadesk"`, `display: "standalone"`, `orientation: "portrait-primary"`)

## Platform Requirements

**Development:**

- Flutter SDK `>=3.38.4` (workspace uses `3.41.5`)
- Dart SDK `>=3.11.3 <4.0.0`
- Android SDK + JDK 17 for Android builds; Chrome for web debugging

**Production:**

- Android device (primary target for shop operator)
- Optional Web/PWA build via `flutter build web`

---

*Stack analysis: 2026-12-20*
