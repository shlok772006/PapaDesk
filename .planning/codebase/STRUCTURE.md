---
last_mapped_commit: a259f946a2a58e7d701a81d4f39e78187196cd5e
last_mapped_at: 2026-12-20
---
# Codebase Structure

**Analysis Date:** 2026-12-20

## Directory Layout

```text
e:\PROJECTS\PapaDesk/
├── AGENTS.md                        # Non-negotiable AI agent & project constraints
├── README.md                        # Project overview
├── prd.md                           # Product Requirements Document
├── architecture.md                  # Intended technical architecture & stack
├── system-design.md                 # Data model, offline sync & atomic increment design
├── database-schema.md               # Firestore collections schema reference
├── information-architecture.md      # Screen hierarchy & navigation plan
├── roadmap.md                       # Phased build order & milestones
├── smart-business-manager-plan-v2.md # Earlier/extended planning document
├── PA.pdf                           # Reference PDF document
├── pubspec.yaml                     # Dart/Flutter dependencies & SDK constraint
├── pubspec.lock                     # Locked dependency versions
├── firebase.json                    # Firebase project config (asia-south1, auth, rules)
├── firestore.rules                  # Firestore security rules (currently open for dev)
├── firestore.indexes.json           # Firestore composite index definitions
├── .firebaserc                      # Firebase project alias mapping
├── .gitignore                       # Git ignore rules
├── .flutter-plugins-dependencies    # Flutter plugin dependency manifest
├── papadesk.iml                     # IntelliJ/Android Studio module file
├── lib/
│   ├── main.dart                    # App entry point, Firebase/Crashlytics/cache init, theme
│   ├── firebase_options.dart        # Generated platform-specific Firebase options
│   ├── models/                      # Immutable Firestore domain models (7 files)
│   │   ├── customer.dart
│   │   ├── payment.dart
│   │   ├── product.dart
│   │   ├── purchase.dart
│   │   ├── sale.dart
│   │   ├── supplier.dart
│   │   └── supplier_payment.dart
│   ├── providers/                   # Riverpod state & DI providers (10 files)
│   │   ├── auth_providers.dart
│   │   ├── customer_providers.dart
│   │   ├── dashboard_providers.dart
│   │   ├── payment_providers.dart
│   │   ├── product_providers.dart
│   │   ├── reports_providers.dart
│   │   ├── repository_providers.dart
│   │   ├── role_provider.dart
│   │   ├── sale_providers.dart
│   │   └── supplier_providers.dart
│   ├── repositories/                # Firestore data layer (6 files)
│   │   ├── customer_repository.dart
│   │   ├── payment_repository.dart
│   │   ├── product_repository.dart
│   │   ├── purchase_repository.dart
│   │   ├── sale_repository.dart
│   │   └── supplier_repository.dart
│   ├── screens/                     # Feature-organized UI screens (20 files)
│   │   ├── home_shell.dart          # Root scaffold, bottom nav bar, silent auth, onboarding
│   │   ├── dashboard/
│   │   │   ├── dashboard_screen.dart
│   │   │   ├── reports_screen.dart
│   │   │   └── search_screen.dart
│   │   ├── inventory/
│   │   │   ├── add_edit_product_screen.dart
│   │   │   └── inventory_screen.dart
│   │   ├── ledger/
│   │   │   ├── add_edit_customer_screen.dart
│   │   │   ├── customer_detail_screen.dart
│   │   │   ├── ledger_screen.dart
│   │   │   └── supplier_detail_screen.dart
│   │   ├── onboarding/
│   │   │   └── onboarding_overlay.dart
│   │   ├── payments/
│   │   │   ├── new_payment_screen.dart
│   │   │   └── payments_screen.dart
│   │   ├── purchases/
│   │   │   ├── add_supplier_dialog.dart
│   │   │   ├── new_purchase_screen.dart
│   │   │   └── purchases_screen.dart
│   │   ├── sales/
│   │   │   ├── add_customer_dialog.dart
│   │   │   ├── new_sale_screen.dart
│   │   │   └── sales_screen.dart
│   │   └── settings/
│   │       └── settings_screen.dart
│   ├── utils/                       # Cross-cutting helpers & extensions (5 files)
│   │   ├── backup_helper.dart
│   │   ├── excel_export_helper.dart
│   │   ├── image_picker_helper.dart
│   │   ├── invoice_helper.dart
│   │   └── offline_extension.dart
│   └── widgets/                     # Shared reusable widgets (6 files)
│       ├── animated_counter.dart
│       ├── customer_selector.dart
│       ├── product_image_widget.dart
│       ├── shimmer_loading.dart
│       ├── supplier_selector.dart
│       └── sync_indicator.dart
├── test/
│   └── widget_test.dart             # Placeholder smoke test
├── android/                         # Android platform project
│   ├── build.gradle.kts
│   ├── settings.gradle.kts
│   ├── gradle.properties
│   ├── local.properties
│   ├── gradlew / gradlew.bat
│   ├── papadesk_android.iml
│   ├── gradle/wrapper/
│   │   └── gradle-wrapper.properties
│   └── app/
│       ├── build.gradle.kts
│       ├── google-services.json
│       └── src/
│           ├── debug/AndroidManifest.xml
│           ├── profile/AndroidManifest.xml
│           └── main/
│               ├── AndroidManifest.xml
│               ├── kotlin/com/papadesk/papadesk/MainActivity.kt
│               └── res/             # drawables, mipmap-* launcher icons, values/styles.xml
└── web/                             # Web platform target
    ├── index.html
    ├── manifest.json
    ├── favicon.png
    └── icons/
        ├── Icon-192.png
        ├── Icon-512.png
        ├── Icon-maskable-192.png
        └── Icon-maskable-512.png
```

*(Note: `.kilo/worktrees/wholesale-toucan/` is a secondary git worktree directory and is excluded from the primary tree above.)*

## Key File Locations

### Entry Points & Configuration

- `lib/main.dart` — App bootstrap, Firebase initialization, `CACHE_SIZE_UNLIMITED` offline cache, Crashlytics setup (non-web), `ProviderScope`, and Material 3 light/dark themes.
- `lib/screens/home_shell.dart` — Main `Scaffold` with 5-tab `NavigationBar` + `IndexedStack`, silent anonymous sign-in, and `OnboardingOverlay`.
- `lib/firebase_options.dart` — Generated `DefaultFirebaseOptions.currentPlatform`.
- `pubspec.yaml` — Dependencies (`firebase_core`, `cloud_firestore`, `firebase_auth`, `firebase_crashlytics`, `flutter_riverpod`, `intl`, `image_picker`, `pdf`, `printing`, `share_plus`, `file_picker`, `path_provider`, `excel`).
- `firebase.json` — Firestore database location (`asia-south1`), rules, indexes, and auth provider config.
- `firestore.rules` — Security rules (dev mode: open read/write).
- `android/app/google-services.json` — Android Firebase configuration.

### Documentation & Specifications (Root)

- `AGENTS.md` — Non-negotiable constraints (no transactions, offline-first writes, no barcode in Phase 1, UI defaults, required `createdBy`, dev-only Firebase project).
- `prd.md` — Business problem statement, users, and product requirements.
- `architecture.md` — High-level stack rationale and architecture diagram.
- `system-design.md` — Firestore data model, offline cache strategy, and `FieldValue.increment()` rules.
- `database-schema.md` — Detailed JSON-style schema documentation for Firestore collections.
- `information-architecture.md` — Intended screen hierarchy and navigation flows.
- `roadmap.md` — Phase 1 build order and exit criteria.

### Core Business Logic (Data Layer)

- `lib/repositories/sale_repository.dart` — Most critical repository: `recordSale()` and `deleteSale()` batched writes.
- `lib/repositories/payment_repository.dart` — `recordPayment()` batched write decrementing `customers.pendingAmount`.
- `lib/repositories/purchase_repository.dart` — `recordPurchase()` batched write updating stock, weighted average cost, and supplier pending balance.
- `lib/repositories/supplier_repository.dart` — Supplier CRUD + `recordSupplierPayment()` batched write.
- `lib/repositories/customer_repository.dart` — Customer CRUD (protects aggregate fields).
- `lib/repositories/product_repository.dart` — Product CRUD (protects `currentStock`).
- `lib/providers/repository_providers.dart` — Dependency injection and `currentUserIdProvider`.
- `lib/utils/offline_extension.dart` — `getOfflineSafe()` cache-first Firestore document reader.

### Testing

- `test/widget_test.dart` — Single placeholder smoke test (`expect(true, isTrue)`). No repository or emulator unit tests exist yet.

## Where to Add New Code

| What you are adding | Where to put it | Pattern to follow |
|---|---|---|
| New Firestore entity / model | `lib/models/<entity>.dart` | Immutable class with `fromFirestore()`, `toFirestore()`, `hasPendingWrites`, and `createdBy` if it is a transaction. |
| New Firestore repository | `lib/repositories/<entity>_repository.dart` | Inject optional `FirebaseFirestore?`, use `WriteBatch` + `FieldValue.increment()` for aggregates, fire-and-forget writes, and `getOfflineSafe()` for reads. Register in `lib/providers/repository_providers.dart`. |
| New Riverpod provider | `lib/providers/<feature>_providers.dart` | Watch repository provider from `lib/providers/repository_providers.dart`. Use `StreamProvider` for live Firestore collections and `Timer`-based invalidation for rolling date windows. |
| New feature screen | `lib/screens/<feature>/<screen_name>_screen.dart` | Group by feature folder (`sales/`, `payments/`, `ledger/`, `inventory/`, `purchases/`, `dashboard/`, `settings/`). Follow `AGENTS.md` UI defaults (large fonts, large tap targets, list selection over typing). |
| New feature dialog | `lib/screens/<feature>/<dialog_name>_dialog.dart` | Keep scoped to the owning feature folder (e.g., `lib/screens/sales/add_customer_dialog.dart`). |
| Shared reusable widget | `lib/widgets/<widget_name>.dart` | Place here only when reused across multiple feature modules. |
| Cross-cutting helper / extension | `lib/utils/<helper_name>.dart` | Pure helpers or Firestore extensions (e.g., export, PDF, media compression). |
| Unit / repository / widget tests | `test/` | Mirror `lib/` structure (e.g., `test/repositories/sale_repository_test.dart`). |

## Naming Conventions

- **Files & directories:** `snake_case` everywhere (`add_edit_product_screen.dart`, `supplier_payment.dart`, `excel_export_helper.dart`).
- **Classes:** `PascalCase` matching the filename (`SaleRepository`, `CustomerSelector`, `DashboardStats`, `ThemeModeNotifier`).
- **Screen suffixes:** `*_screen.dart` for full pages, `*_dialog.dart` for modal dialogs, `*_overlay.dart` for root overlays (`onboarding_overlay.dart`).
- **Layer suffixes:** `*_repository.dart`, `*_providers.dart`, `*_helper.dart`, `*_extension.dart`.
- **Riverpod providers:** `camelCase` ending in `Provider` (e.g., `customersProvider`, `saleRepositoryProvider`, `currentUserIdProvider`, `activeTabProvider`).
- **Firestore collections:** Generally `snake_case` plural (`customers`, `products`, `sales`, `payments`, `purchases`, `suppliers`, `supplier_payments`, `users`). *(Note: `lib/utils/excel_export_helper.dart` currently references `supplierPayments` instead of `supplier_payments`.)*

---

*Structure analysis: 2026-12-20*
