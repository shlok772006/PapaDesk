---
last_mapped_commit: a259f946a2a58e7d701a81d4f39e78187196cd5e
last_mapped_at: 2026-12-20
---
# External Integrations

**Analysis Date:** 2026-12-20

## APIs & External Services

**Firebase Platform (Google Cloud):**

- Project configured in code: `papadesk-dev` (referenced in `lib/firebase_options.dart` and `android/app/google-services.json`)
- Region configured for Firestore: `asia-south1` (`firebase.json`)
- Storage bucket declared in Firebase options: `papadesk-dev.firebasestorage.app` (no `firebase_storage` package is installed in `pubspec.yaml`; product images are stored inline as base64 Data URLs via `lib/utils/image_picker_helper.dart`)

**No Other Third-Party REST APIs:**

- No `http`/`dio` client dependencies are declared in `pubspec.yaml`.
- All data persistence, auth, and crash reporting go through the Firebase SDKs.

## Data Storage

**Primary Database — Cloud Firestore (`cloud_firestore`):**

- Database instance: `(default)` (`firebase.json`)
- Offline persistence explicitly configured in `lib/main.dart`:
  ```dart
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: true,
    cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
  );
  ```
- Offline-safe reads:
  - `DocumentReferenceOfflineGet.getOfflineSafe()` in `lib/utils/offline_extension.dart` attempts `Source.cache` first, then falls back to server.
  - `BackupHelper` (`lib/utils/backup_helper.dart`) and `ExcelExportHelper` (`lib/utils/excel_export_helper.dart`) also query `Source.cache` first with fallback to `Source.server`.
- Collections accessed by the app:
  - `customers` (`lib/repositories/customer_repository.dart`, `lib/utils/backup_helper.dart`, `lib/utils/excel_export_helper.dart`)
  - `products` (`lib/repositories/product_repository.dart`, `lib/utils/backup_helper.dart`, `lib/utils/excel_export_helper.dart`)
  - `suppliers` (`lib/repositories/supplier_repository.dart`, `lib/utils/backup_helper.dart`, `lib/utils/excel_export_helper.dart`)
  - `sales` (`lib/repositories/sale_repository.dart`, `lib/utils/backup_helper.dart`, `lib/utils/excel_export_helper.dart`)
  - `payments` (`lib/repositories/payment_repository.dart`, `lib/utils/backup_helper.dart`, `lib/utils/excel_export_helper.dart`)
  - `purchases` (`lib/repositories/purchase_repository.dart`, `lib/utils/backup_helper.dart`, `lib/utils/excel_export_helper.dart`)
  - `supplierPayments` (`lib/utils/excel_export_helper.dart`; check supplier repository for writes)
  - `users` (`lib/providers/auth_providers.dart`, `lib/screens/settings/settings_screen.dart`, `lib/screens/onboarding/onboarding_overlay.dart`)
- Security rules: `firestore.rules` currently allows unrestricted read/write (`allow read, write: if true;`) for dev testing.
- Composite indexes: none configured in `firestore.indexes.json` (`indexes: []`).

**Local Storage & Cache:**

- Firestore local offline cache (`Settings.CACHE_SIZE_UNLIMITED`, backed by SQLite on Android / IndexedDB on Web).
- Temporary filesystem files via `path_provider` (`getTemporaryDirectory()`) for generated `.json` backups (`lib/utils/backup_helper.dart`) and `.xlsx` exports (`lib/utils/excel_export_helper.dart`).
- No separate local database (no Hive, Drift, SQLite, or SharedPreferences in `pubspec.yaml`).
- Theme preference (`themeModeProvider` in `lib/providers/auth_providers.dart`) is held in memory only (`ThemeMode.light` default).

**File / Media Storage:**

- No Firebase Storage SDK is used.
- Product thumbnails are picked via `image_picker` (`maxWidth: 200`, `maxHeight: 200`, `imageQuality: 60`) and encoded as `data:image/<ext>;base64,...` strings (`lib/utils/image_picker_helper.dart`).

## Authentication & Identity

**Firebase Authentication (`firebase_auth`):**

- Auth provider enabled in `firebase.json`: `emailPassword: true`.
- Auth domain (Web): `papadesk-dev.firebaseapp.com` (`lib/firebase_options.dart`).
- Web reCAPTCHA container present in `web/index.html` (`<div id="recaptcha-container">`) for phone auth compatibility; `lib/screens/settings/settings_screen.dart` reads `currentUser?.phoneNumber`.
- Current user tracking:
  - `authStateProvider` (`lib/providers/auth_providers.dart`) exposes `FirebaseAuth.instance.authStateChanges()`.
  - `currentUserIdProvider` (`lib/providers/repository_providers.dart`) returns `auth.currentUser?.uid ?? 'anonymous'` for the required `createdBy` field on transactions.
  - `isAdminProvider` (`lib/providers/role_provider.dart`) reads the cached ID token (`getIdTokenResult(false)` so it works offline) and checks `claims?['role'] == 'admin'`.
- Note: `lib/main.dart` mounts `HomeShell` directly without a mandatory login gate.

## Monitoring & Observability

**Error Tracking:**

- `firebase_crashlytics` (`lib/main.dart`) captures:
  - `FlutterError.onError` -> `FirebaseCrashlytics.instance.recordFlutterFatalError`
  - `PlatformDispatcher.instance.onError` -> `FirebaseCrashlytics.instance.recordError(..., fatal: true)`
- Guarded with `if (!kIsWeb)` because Crashlytics is only wired for non-web targets.
- Note: `com.google.firebase.crashlytics` Gradle plugin is not currently declared in `android/settings.gradle.kts` or `android/app/build.gradle.kts`.

**Analytics:**

- None configured (`measurementId: null` in `lib/firebase_options.dart`, no `firebase_analytics` package).

## Export, Backup & Sharing Integrations

**PDF Generation & Printing:**

- `pdf` (`lib/utils/invoice_helper.dart`) generates A4 PDFs client-side for:
  - Sale invoices (`generateInvoicePdf`)
  - Customer ledger account statements (`generateLedgerStatementPdf`)
  - Supplier purchase bills (`generatePurchasePdf`)
  - Supplier ledger account statements (`generateSupplierLedgerStatementPdf`)
- `printing` provides in-app preview/print/save actions from:
  - `lib/screens/sales/sales_screen.dart`
  - `lib/screens/purchases/purchases_screen.dart`
  - `lib/screens/ledger/customer_detail_screen.dart`
  - `lib/screens/ledger/supplier_detail_screen.dart`

**Excel Export:**

- `excel` (`lib/utils/excel_export_helper.dart`) generates a monthly `.xlsx` workbook (`PapaDesk_<Month>_<Year>.xlsx`) with 7 sheets:
  - `Sales`, `Payments Received`, `Purchases`, `Supplier Payments`, `Customers`, `Products`, `Suppliers`
- Writes to `getTemporaryDirectory()` and shares via `share_plus` (`Share.shareXFiles`).

**JSON / Base64 Backup & Restore:**

- `lib/utils/backup_helper.dart` exports/restores 6 collections (`customers`, `products`, `sales`, `payments`, `purchases`, `suppliers`) in schema `version: 1`.
  - Note: `supplierPayments` is exported in `ExcelExportHelper` but is not currently included in `BackupHelper`.
- Supports:
  - Base64-encoded backup code generation and restore (`generateBackupCode`, `restoreBackupCode`)
  - `.json` file export via `path_provider` + `share_plus` (`exportBackupToFile`)
  - `.json` (or legacy base64) file import via `file_picker` (`restoreBackupFromFile`, `lib/screens/settings/settings_screen.dart`)
- Restores execute offline-safe Firestore batched writes chunked at 400 operations per batch using `SetOptions(merge: true)`.

**System Share Sheet / WhatsApp Formatting:**

- `share_plus` shares formatted text receipts and statements (`Share.share`) with WhatsApp-compatible markdown (`*bold*`, `_italic_`) from `lib/utils/invoice_helper.dart`, and shares files (`Share.shareXFiles`) for backups and Excel exports.

## Platform Permissions

**Android (`android/app/src/main/AndroidManifest.xml`):**

- No custom runtime `<uses-permission>` entries are declared in the main manifest.
- `<queries>` declares `android.intent.action.PROCESS_TEXT` (`text/plain`) for Flutter text processing.
- Plugin manifests (merged at build time) supply permissions as needed for `firebase_core`/`cloud_firestore`, `image_picker`, `share_plus`, `file_picker`, and `printing`.
- `android/app/src/debug/AndroidManifest.xml` and `android/app/src/profile/AndroidManifest.xml` explicitly declare `android.permission.INTERNET` for Flutter dev/profile tooling.

**Web (`web/index.html`, `web/manifest.json`):**

- Standalone PWA capabilities with icons in `web/icons/`.
- Uses browser IndexedDB for Firestore persistence and browser file/share APIs via plugin web implementations (`cloud_firestore_web`, `firebase_auth_web`, `firebase_core_web`, `image_picker_for_web`, `url_launcher_web`).

## Environment Separation (Dev vs Prod)

- **Documented target names** (`AGENTS.md`, `architecture.md`):
  - Dev: `smart-business-manager-dev`
  - Prod: `smart-business-manager-prod` (must never be touched during development)
- **Actually configured Firebase project in code**:
  - `papadesk-dev` in `lib/firebase_options.dart` (Web & Android) and `android/app/google-services.json` (Android)
  - `.firebaserc` has empty `projects: {}` (no CLI project aliases defined)
- **Credentials & Secret Handling:**
  - Actual Firebase API keys and mobile app IDs live in `lib/firebase_options.dart` and `android/app/google-services.json` and are intentionally omitted from this document.
  - No `.env` file or flavor-based build switching (`dev` vs `prod` flavors / `--dart-define`) is currently configured in `lib/firebase_options.dart` or `android/app/build.gradle.kts`.

---

*Integration audit: 2026-12-20*
