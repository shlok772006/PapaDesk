---
last_mapped_commit: a259f946a2a58e7d701a81d4f39e78187196cd5e
last_mapped_at: 2026-12-20
---
# Coding Conventions

**Analysis Date:** 2026-12-20

## Static Analysis & Lint Rules

- **Analyzer config:** `analysis_options.yaml` includes `package:flutter_lints/flutter.yaml` (from `flutter_lints: ^6.0.0` in `pubspec.yaml`).
- **Custom rule overrides:** None enabled. Both `avoid_print` and `prefer_single_quotes` remain commented out (defaults from `flutter_lints` apply).
- **Formatting / SDK:** Dart SDK `^3.11.3` with Material 3 (`useMaterial3: true` in `lib/main.dart`).
- **Single quotes:** Consistently used across Dart source files for string literals and imports.
- **Relative imports:** Used for internal project files (`../models/customer.dart`, `../../providers/repository_providers.dart`), and `package:` imports for external packages (`package:cloud_firestore/cloud_firestore.dart`, `package:flutter_riverpod/flutter_riverpod.dart`).

## Naming Conventions

| Artifact | Convention | Examples |
|---|---|---|
| Files & directories | `snake_case.dart` | `lib/models/supplier_payment.dart`, `lib/repositories/sale_repository.dart`, `lib/screens/sales/new_sale_screen.dart` |
| Feature directories | Plural nouns by domain under `lib/screens/` | `dashboard/`, `inventory/`, `ledger/`, `onboarding/`, `payments/`, `purchases/`, `sales/`, `settings/` |
| Classes / Widgets / Models | `PascalCase` | `Customer`, `SaleItem`, `SaleRepository`, `CustomerSelector`, `HomeShell` |
| Private widget/helper classes | `_PascalCase` | `_CustomerTile`, `_CartItem`, `_ProductAggregator`, `_ProductPickerSheet` |
| Riverpod providers | `camelCase` + `Provider` suffix | `customersProvider`, `saleRepositoryProvider`, `dashboardStatsProvider`, `isAdminProvider`, `activeTabProvider` |
| Riverpod notifiers | `PascalCase` + `Notifier` suffix | `ThemeModeNotifier`, `ActiveTabNotifier` |
| Methods & variables | `camelCase` | `recordSale()`, `getOfflineSafe()`, `pendingAmount`, `hasPendingWrites` |
| Private fields | `_camelCase` | `_firestore`, `_collection`, `_searchQuery`, `_saving`, `_currencyFormat` |

## Directory & Layer Conventions

- `lib/models/` — Immutable Dart data classes with `const` constructors, one file per Firestore collection/entity (`customer.dart`, `product.dart`, `sale.dart`, `payment.dart`, `purchase.dart`, `supplier.dart`, `supplier_payment.dart`).
- `lib/repositories/` — One repository per collection (`CustomerRepository`, `ProductRepository`, `SaleRepository`, `PaymentRepository`, `PurchaseRepository`, `SupplierRepository`). Accepts optional `FirebaseFirestore? firestore` constructor parameter for dependency injection and testability.
- `lib/providers/` — Riverpod providers grouped by domain (`auth_providers.dart`, `customer_providers.dart`, `dashboard_providers.dart`, `payment_providers.dart`, `product_providers.dart`, `reports_providers.dart`, `repository_providers.dart`, `role_provider.dart`, `sale_providers.dart`, `supplier_providers.dart`).
- `lib/screens/` — Full-page UI screens organized by feature tab/flow, plus `lib/screens/home_shell.dart` as the root navigation shell.
- `lib/widgets/` — Reusable UI components (`animated_counter.dart`, `customer_selector.dart`, `product_image_widget.dart`, `shimmer_loading.dart`, `supplier_selector.dart`, `sync_indicator.dart`).
- `lib/utils/` — Cross-cutting helpers (`offline_extension.dart`, `backup_helper.dart`, `excel_export_helper.dart`, `image_picker_helper.dart`, `invoice_helper.dart`).

## Model Conventions

- **Immutability:** All fields are `final` with `const` constructors and sensible defaults (`this.address = ''`, `this.currentStock = 0`, `this.method = 'cash'`, `this.hasPendingWrites = false`).
- **Firestore deserialization:** Every top-level model defines `factory Model.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc)` using defensive null-coalescing and safe numeric casts:
  ```dart
  totalPurchases: (data['totalPurchases'] as num?)?.toDouble() ?? 0,
  currentStock: (data['currentStock'] as num?)?.toInt() ?? 0,
  createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
  hasPendingWrites: doc.metadata.hasPendingWrites,
  ```
- **Nested item deserialization:** Embedded line-item classes (`SaleItem` in `lib/models/sale.dart`, `PurchaseItem` in `lib/models/purchase.dart`) use `factory Item.fromMap(Map<String, dynamic> map)` and `Map<String, dynamic> toMap()`.
  - `SaleItem.fromMap()` supports legacy fallback from `unitCost` when `purchasePrice` is absent.
- **Firestore serialization:** Every top-level model defines `Map<String, dynamic> toFirestore()`.
  - `Customer.toFirestore()` (`lib/models/customer.dart`) forces `totalPurchases: 0`, `pendingAmount: 0`, and uses the device clock `Timestamp.fromDate(DateTime.now())` instead of `FieldValue.serverTimestamp()` so writes work offline.
- **Editable-field separation:** `Customer` (`lib/models/customer.dart`) and `Product` (`lib/models/product.dart`) define `toEditableMap()` to exclude aggregate fields (`totalPurchases`, `pendingAmount`, `currentStock`). Note: `Supplier` (`lib/models/supplier.dart`) does not yet follow this convention.
- **Computed getters:** Business-derived values are getters on the model (`Product.isLowStock`, `Sale.balanceDue`, `Purchase.balanceDue`).
- **Sync metadata:** Every top-level model carries `final bool hasPendingWrites` populated from `doc.metadata.hasPendingWrites`.
- **Mandatory audit field:** `createdBy` is present on `Sale`, `Payment`, `Purchase`, and `SupplierPayment` (required by `AGENTS.md` constraint #6). In `Purchase.fromFirestore()` and `SupplierPayment.fromFirestore()`, missing values default to `'anonymous'`; in `Sale.fromFirestore()` and `Payment.fromFirestore()`, they default to `''`.
- **No barcode field:** `Product` intentionally omits any barcode field per `AGENTS.md` constraint #3.

## Repository & Offline-First Conventions

- **No Firestore transactions:** `currentStock`, `pendingAmount`, and `totalPurchases` are updated exclusively via `FieldValue.increment()` inside a `WriteBatch` (never `runTransaction()`), per `AGENTS.md` constraint #1.
  - Verified in `SaleRepository.recordSale()` / `deleteSale()`, `PaymentRepository.recordPayment()`, `PurchaseRepository.recordPurchase()`, and `SupplierRepository.recordSupplierPayment()`.
- **Fire-and-forget offline writes:** Mutating methods do not `await` server acknowledgment:
  - Single-doc writes: `docRef.set(...).catchError((e) {});`, `.update(...).catchError((e) {});`, `.delete().catchError((e) {});`.
  - Batched writes: `batch.commit().catchError((e) {});`.
  - `Future<String>` add/record methods generate `docRef = _collection.doc()` locally and return `docRef.id` immediately so the UI is never blocked offline.
- **Cache-first reads:** `lib/utils/offline_extension.dart` adds `DocumentReferenceOfflineGet.getOfflineSafe()`, which queries `Source.cache` first and falls back to the server only on cache miss/error.
  - Used by `CustomerRepository.getCustomer()`, `ProductRepository.getProduct()`, `SaleRepository.getSale()`, `PaymentRepository.getPayment()`, `SupplierRepository.getSupplier()`, and `PurchaseRepository.recordPurchase()`.
  - **Inconsistency:** `PurchaseRepository.getPurchase()` (`lib/repositories/purchase_repository.dart`) calls `.get()` directly instead of `.getOfflineSafe()`.
- **Safety stripping on updates:** `CustomerRepository.updateCustomer()` strips `totalPurchases` and `pendingAmount`; `ProductRepository.updateProduct()` strips `currentStock`. **Inconsistency:** `SupplierRepository.updateSupplier()` does not strip `pendingAmount`.
- **Doc ref helpers:** `CustomerRepository`, `ProductRepository`, and `SupplierRepository` expose `docRef(String id)` for cross-collection batched writes.
- **Offline cache initialization:** `lib/main.dart` sets `persistenceEnabled: true` and `cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED`.
- **Offline-safe auth claims:** `isAdminProvider` (`lib/providers/role_provider.dart`) calls `user.getIdTokenResult(false)` (cached token) so role checks work offline. Note: its doc comment still mentions `getIdTokenResult(true)`.

## State Management Conventions (Riverpod 3)

- Package: `flutter_riverpod: ^3.3.2` wrapped in `ProviderScope` at root (`lib/main.dart`).
- **Provider types used:**
  - `Provider` for singletons, repositories, derived synchronous values (`repository_providers.dart`, `dashboardStatsProvider`, `customerLedgerProvider`, `supplierLedgerProvider`, `recentTransactionsProvider`, `categoriesProvider`).
  - `StreamProvider` and `StreamProvider.family` for real-time Firestore queries (`customersProvider`, `productsProvider`, `todaysSalesProvider`, `customerSalesProvider`, `reportsProvider`).
  - `FutureProvider` and `FutureProvider.family` for one-shot async lookups (`isAdminProvider`, `supplierFutureProvider`).
  - `NotifierProvider` with `Notifier<T>` subclasses for local mutable UI state (`themeModeProvider`, `activeTabProvider`).
- **Widget base classes:**
  - `ConsumerWidget` for stateless reactive screens (`DashboardScreen`, `PapaDeskApp`).
  - `ConsumerStatefulWidget` / `ConsumerState` for screens with local form controllers or flags (`HomeShell`, `NewSaleScreen`, `CustomerSelector`).
- **Time-windowed stream refresh:** `todaysSalesProvider` (`lib/providers/sale_providers.dart`) and the three 30-day stream providers in `lib/providers/payment_providers.dart` schedule a `Timer(const Duration(seconds: 60), () => ref.invalidateSelf())` and cancel it via `ref.onDispose(timer.cancel)` so date windows stay fresh past midnight.
- **AsyncValue composition:** Aggregating providers (`dashboardStatsProvider`, `customerLedgerProvider`, `supplierLedgerProvider`, `recentTransactionsProvider`) manually check `.isLoading` and `.hasError` on each watched upstream `AsyncValue` and propagate the first error or return `AsyncValue.loading()`.
- **UI rendering:** Screens use `asyncValue.when(loading: ..., error: ..., data: ...)` or `.maybeWhen(...)`.

## UI & Accessibility Conventions

- **Non-technical defaults (`AGENTS.md` §5):** Large fonts, large tap targets, minimal typing, list selection over free-text entry, and plain labels without technical jargon.
- **Theme typography (`lib/main.dart`):**
  - `bodyLarge`: `fontSize: 18`
  - `bodyMedium`: `fontSize: 16`
  - `titleLarge`: `fontSize: 24`, bold
  - `appBarTheme.titleTextStyle`: `fontSize: 22`, bold
  - Input padding: `EdgeInsets.symmetric(horizontal: 16, vertical: 16)` with rounded `12`px borders.
- **Tap targets & sizing:**
  - Bottom `NavigationBar` height is `72` with `NavigationDestinationLabelBehavior.alwaysShow` (`lib/screens/home_shell.dart`).
  - Primary action buttons use `height: 52` (`CustomerSelector` "Add New Customer" button).
  - Icons in app bars and search fields are enlarged (`size: 28`).
  - Cards use `16`px border radius and `16`px internal padding (`lib/main.dart`, `lib/widgets/customer_selector.dart`).
- **Currency formatting:** `NumberFormat.currency(locale: 'en_IN', symbol: '₹')` for UI (`CustomerSelector`, `DashboardScreen`, `NewSaleScreen`); `NumberFormat.currency(locale: 'en_IN', symbol: 'Rs ')` in PDF invoices (`lib/utils/invoice_helper.dart`) to avoid missing glyph rendering.
- **User-friendly feedback:** Validation and save confirmations use `SnackBar` with green background + checkmark (`'Sale recorded successfully ✓'`) for success and red background (`fontSize: 16`) for errors (`lib/screens/sales/new_sale_screen.dart`).
- **Local-first UX flags:** Onboarding dismissal (`_onboardingDismissed` in `lib/screens/home_shell.dart`) updates local state immediately rather than waiting for Firestore sync.
- **Sync indicator widget:** `SyncIndicator` (`lib/widgets/sync_indicator.dart`) accepts `hasPendingWrites`, though it currently returns `const SizedBox.shrink()` (no-op placeholder).

## Error Handling & Logging

- **Global error capture (`lib/main.dart`):** On non-web platforms (`!kIsWeb`), `FlutterError.onError` forwards to `FirebaseCrashlytics.instance.recordFlutterFatalError` and `PlatformDispatcher.instance.onError` forwards to `FirebaseCrashlytics.instance.recordError(..., fatal: true)`.
- **Silent catch in repositories:** All fire-and-forget Firestore writes in `lib/repositories/*.dart` use `.catchError((e) {})` with no logging, which silently drops permission or validation failures.
- **UI error handling:** Form submissions (`NewSaleScreen._saveSale()`) wrap repository calls in `try/catch`, show a red `SnackBar` via `_showError(...)`, and reset `_saving = false` when `mounted`.
- **Logging:** No structured logger package is used. Only two `debugPrint()` calls exist in the codebase (`lib/screens/home_shell.dart` for silent anonymous sign-in failure, `lib/utils/image_picker_helper.dart` for image picker errors). No `print()` calls exist.

## Comments & Documentation Conventions

- **Dart doc comments (`///`):** Consistently used on classes, models, repository methods, providers, and public widgets to explain *why* constraints exist.
- **Requirement/audit cross-references:** Inline comments frequently reference `AGENTS.md` constraints (e.g., `AGENTS.md constraint #1`, `#2`, `#3`, `#6`), design docs (`system-design.md §2`, `system-design.md §3`, `roadmap.md`), and prior audit/fix IDs (e.g., `(H7 fix)`, `(H8 fix)`, `(C2 fix)`, `(C3 fix)`, `(M5 fix)`, `(M12 fix)`).
- **Critical section banners:** `SaleRepository` (`lib/repositories/sale_repository.dart`) uses a Unicode box banner highlighting that `recordSale()` is the most critical method and must never use a Firestore transaction.
- **Section dividers:** `lib/providers/repository_providers.dart` uses `// ── Repository providers ──` comment dividers.

---
*Conventions analysis: 2026-12-20*
