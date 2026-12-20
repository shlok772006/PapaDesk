---
last_mapped_commit: a259f946a2a58e7d701a81d4f39e78187196cd5e
last_mapped_at: 2026-12-20
---
# Architecture

**Analysis Date:** 2026-12-20

## Pattern Overview

**Overall:** Layered Offline-First MVVM/Repository Architecture (Flutter + Riverpod + Cloud Firestore)

PapaDesk is a single-business retail/wholesale electronics-accessories management app designed around **offline reliability** and **minimal operator friction**. Rather than using a separate local SQLite/Hive database, it relies on **Cloud Firestore's built-in offline persistence cache** configured to `Settings.CACHE_SIZE_UNLIMITED`.

**Key Characteristics:**

- **Offline-first atomic writes:** All aggregate mutations (`currentStock`, `pendingAmount`, `totalPurchases`) use `WriteBatch` + `FieldValue.increment()` — **never** Firestore transactions (which fail offline).
- **Fire-and-forget writes:** Repositories call `batch.commit().catchError(...)` or `docRef.set(...).catchError(...)` without awaiting server acknowledgment, so UI flows complete immediately with zero network connectivity.
- **Reactive streaming UI:** Screens watch Riverpod `StreamProvider` / `Provider` abstractions backed by Firestore `.snapshots()` streams, updating immediately from local cache and syncing transparently in the background.
- **Required audit field:** `createdBy` (current Firebase Auth UID or `'anonymous'`) is required on every `sales`, `payments`, `purchases`, and `supplier_payments` document.
- **Device-clock timestamps:** Creation timestamps use `Timestamp.fromDate(DateTime.now())` rather than server timestamps so records order consistently offline.
- **Environment separation:** Configured for `smart-business-manager-dev` during development (production project `smart-business-manager-prod` is untouched).

## Layers

### 1. Entry Point & App Shell

- **Purpose:** Initialize Firebase, configure unlimited Firestore offline cache, wire Crashlytics (non-web), provide global Riverpod scope, manage Material 3 Rose Gold/Platinum theming, and host root navigation + silent anonymous authentication.
- **Location:** `lib/main.dart`, `lib/screens/home_shell.dart`, `lib/firebase_options.dart`
- **Depends on:** `firebase_core`, `cloud_firestore`, `firebase_auth`, `firebase_crashlytics`, `flutter_riverpod`, `lib/providers/auth_providers.dart`, `lib/providers/dashboard_providers.dart`
- **Notes:** `HomeShell` silently runs `FirebaseAuth.instance.signInAnonymously()` in `initState()` if `currentUser == null`. Onboarding overlay dismissal uses local `_onboardingDismissed` state so it dismisses instantly without waiting for Firestore sync.

### 2. Models (Domain Entities)

- **Purpose:** Immutable Dart classes representing Firestore documents and nested line-item objects, with `fromFirestore()`, `toFirestore()`, and (where appropriate) `toEditableMap()` serializers.
- **Location:** `lib/models/`
  - `lib/models/customer.dart` (`Customer`) — aggregate fields `totalPurchases`, `pendingAmount` initialized to `0` on creation and excluded from `toEditableMap()`.
  - `lib/models/product.dart` (`Product`) — includes `isLowStock` computed getter (`!isOneOff && minStock > 0 && currentStock < minStock`), optional `imageBase64` Data URL, and no barcode field (Phase 1 constraint).
  - `lib/models/sale.dart` (`Sale`, `SaleItem`) — captures historic `purchasePrice` per line item at checkout for accurate profit reporting; includes `balanceDue` getter and required `createdBy`.
  - `lib/models/payment.dart` (`Payment`) — customer dues payment with optional `saleId`, `method` (default `'cash'`), and required `createdBy`.
  - `lib/models/purchase.dart` (`Purchase`, `PurchaseItem`) — stock inward from supplier with `balanceDue` getter (clamped to `>= 0`), `paidAmount`, `paymentMethod`, and required `createdBy`.
  - `lib/models/supplier.dart` (`Supplier`) — vendor record with `pendingAmount`.
  - `lib/models/supplier_payment.dart` (`SupplierPayment`) — payment made to a supplier with required `createdBy`.
- **Common metadata:** Every model exposes `hasPendingWrites` populated from `doc.metadata.hasPendingWrites`.

### 3. Repositories (Data Layer)

- **Purpose:** Encapsulate all Firestore collection access, enforce offline-safe `WriteBatch` + `FieldValue.increment()` rules, and strip protected aggregate fields from generic update maps.
- **Location:** `lib/repositories/`
  - `lib/repositories/sale_repository.dart` (`SaleRepository`) — collection `sales`. `recordSale()` and `deleteSale()` atomically update `sales`, `products.currentStock`, and `customers.totalPurchases`/`pendingAmount` in one `WriteBatch`.
  - `lib/repositories/payment_repository.dart` (`PaymentRepository`) — collection `payments`. `recordPayment()` atomically writes `payments` doc and decrements `customers.pendingAmount`.
  - `lib/repositories/purchase_repository.dart` (`PurchaseRepository`) — collection `purchases`. `recordPurchase()` atomically writes `purchases` doc, increments `suppliers.pendingAmount` (when `balanceDue > 0`), increments `products.currentStock`, and recalculates weighted average `purchasePrice` using `getOfflineSafe()`.
  - `lib/repositories/customer_repository.dart` (`CustomerRepository`) — collection `customers`. `updateCustomer()` explicitly removes `totalPurchases` and `pendingAmount` before calling `.update()`.
  - `lib/repositories/product_repository.dart` (`ProductRepository`) — collection `products`. `updateProduct()` explicitly removes `currentStock`. `getLowStockProducts()` filters client-side (Firestore cannot compare two document fields).
  - `lib/repositories/supplier_repository.dart` (`SupplierRepository`) — collections `suppliers` and `supplier_payments`. `recordSupplierPayment()` atomically writes `supplier_payments` doc and decrements `suppliers.pendingAmount`.
- **Depends on:** `cloud_firestore`, `lib/models/`, `lib/utils/offline_extension.dart`

### 4. Providers (State Management)

- **Purpose:** Wire dependency injection (repositories, Firebase instances, current user ID) and expose reactive `StreamProvider`, `FutureProvider`, `Provider`, and `NotifierProvider` abstractions to the UI.
- **Location:** `lib/providers/`
  - `lib/providers/repository_providers.dart` — singletons for `firestoreProvider`, `authProvider`, `currentUserIdProvider` (returns UID or `'anonymous'`), and all 6 repository providers.
  - `lib/providers/auth_providers.dart` — `authStateProvider`, `themeModeProvider` (`ThemeModeNotifier`), `userProfileProvider` (streams `users/{uid}`).
  - `lib/providers/role_provider.dart` — `isAdminProvider` reads cached ID token claim `role == 'admin'` via `user.getIdTokenResult(false)` so it works offline.
  - `lib/providers/customer_providers.dart` — `customersProvider`, `customersWithPendingProvider`, `customerLedgerProvider` (merges sales + payments newest-first via `LedgerEntry`).
  - `lib/providers/product_providers.dart` — `productsProvider` (filters out sold-out `isOneOff` items), `lowStockProductsProvider`, `categoriesProvider` (derived unique sorted list).
  - `lib/providers/sale_providers.dart` — `todaysSalesProvider` (auto-invalidates every 60s via `Timer` to handle midnight rollover), `customerSalesProvider`.
  - `lib/providers/payment_providers.dart` — `customerPaymentsProvider`, 30-day rolling stream providers (`recentPaymentsStreamProvider`, `recentSalesStreamProvider`, `recentPurchasesStreamProvider` with 60s auto-invalidation), and `recentTransactionsProvider` (unified `CashTransaction` feed).
  - `lib/providers/supplier_providers.dart` — `suppliersProvider`, `supplierFutureProvider`, `supplierPurchasesProvider`, `supplierPaymentsProvider`, `supplierLedgerProvider` (merges purchases + supplier payments via `SupplierLedgerEntry`).
  - `lib/providers/dashboard_providers.dart` — `dashboardStatsProvider` (aggregates today's sales, pending dues, stock valuation, low-stock count, customer count) and `activeTabProvider` (`ActiveTabNotifier`).
  - `lib/providers/reports_providers.dart` — `reportsProvider` (family by `DateTimeRange`), computes total revenue, profit (using historic `SaleItem.purchasePrice` with live product fallback), and top 5 products.

### 5. Screens (Presentation Layer)

- **Purpose:** Feature-grouped Flutter screens consuming Riverpod providers and invoking repository methods for mutations.
- **Location:** `lib/screens/`
  - Dashboard & Global: `dashboard/dashboard_screen.dart`, `dashboard/reports_screen.dart`, `dashboard/search_screen.dart`
  - Sales: `sales/sales_screen.dart`, `sales/new_sale_screen.dart`, `sales/add_customer_dialog.dart`
  - Payments: `payments/payments_screen.dart`, `payments/new_payment_screen.dart`
  - Ledger: `ledger/ledger_screen.dart`, `ledger/customer_detail_screen.dart`, `ledger/add_edit_customer_screen.dart`, `ledger/supplier_detail_screen.dart`
  - Inventory: `inventory/inventory_screen.dart`, `inventory/add_edit_product_screen.dart`
  - Purchases: `purchases/purchases_screen.dart`, `purchases/new_purchase_screen.dart`, `purchases/add_supplier_dialog.dart`
  - Settings & Onboarding: `settings/settings_screen.dart`, `onboarding/onboarding_overlay.dart`
  - Navigation Shell: `home_shell.dart`

### 6. Reusable Widgets

- **Purpose:** Shared UI components used across multiple feature screens.
- **Location:** `lib/widgets/`
  - `animated_counter.dart` — animated numeric counter for KPIs.
  - `customer_selector.dart` — list-based customer picker (minimizes typing).
  - `supplier_selector.dart` — list-based supplier picker.
  - `product_image_widget.dart` — renders Base64 Data URL product thumbnails.
  - `shimmer_loading.dart` — skeleton loading placeholders.
  - `sync_indicator.dart` — sync status widget stub (currently returns `const SizedBox.shrink()`).

### 7. Utilities & Helpers

- **Purpose:** Cross-cutting helpers for offline reads, PDF invoices, Excel export, Base64 backup/restore, and compressed image picking.
- **Location:** `lib/utils/`
  - `offline_extension.dart` — `DocumentReferenceOfflineGet.getOfflineSafe()` extension (cache-first `Source.cache`, fallback to server).
  - `invoice_helper.dart` — generates PDF invoices/receipts (`pdf`, `printing`, `share_plus`).
  - `excel_export_helper.dart` — exports monthly `.xlsx` workbooks with 7 sheets using cache-first Firestore queries.
  - `backup_helper.dart` — JSON/Base64 export & batch-restore of Firestore collections with timestamp serialization.
  - `image_picker_helper.dart` — `pickImageAsBase64()` compresses gallery images to 200x200 JPEG/PNG Data URLs (~3-5KB) stored inline on product docs.

## Data Flow & Navigation

### Navigation Architecture

`HomeShell` (`lib/screens/home_shell.dart`) uses a persistent bottom `NavigationBar` paired with an `IndexedStack` so tab state stays alive when switching tabs. Tab index is controlled globally by `activeTabProvider` (`lib/providers/dashboard_providers.dart`):

| Index | Label | Screen |
|---|---|---|
| 0 | Home | `DashboardScreen` (`lib/screens/dashboard/dashboard_screen.dart`) |
| 1 | Sales | `SalesScreen` (`lib/screens/sales/sales_screen.dart`) |
| 2 | Payments | `PaymentsScreen` (`lib/screens/payments/payments_screen.dart`) |
| 3 | Ledger | `LedgerScreen` (`lib/screens/ledger/ledger_screen.dart`) |
| 4 | Inventory | `InventoryScreen` (`lib/screens/inventory/inventory_screen.dart`) |

Secondary flows (`NewSaleScreen`, `NewPaymentScreen`, `PurchasesScreen`, `ReportsScreen`, `SearchScreen`, `SettingsScreen`, detail/edit screens) are pushed imperatively via `Navigator` routes (no named router package).

### Offline-First Firestore Write Flow

```mermaid
sequenceDiagram
    participant UI as Screen (ConsumerWidget)
    participant Auth as currentUserIdProvider
    participant Repo as Repository
    participant Cache as Firestore Local Cache
    participant Cloud as Firestore Server

    UI->>Auth: Read UID (or 'anonymous')
    UI->>Repo: recordSale(sale) / recordPayment(payment) / recordPurchase(purchase)
    Repo->>Repo: Create WriteBatch
    Repo->>Repo: batch.set(transactionDoc, toFirestore()) [includes createdBy]
    Repo->>Repo: batch.update(targetDoc, {field: FieldValue.increment(delta)})
    Repo->>Cache: batch.commit() [fire-and-forget, .catchError()]
    Repo-->>UI: Return generated docRef.id immediately
    Cache-->>UI: .snapshots() emits updated local state immediately
    Cache->>Cloud: Sync queued batch when connectivity returns
```

### Summary of Atomic `WriteBatch` Operations

| Operation | Repository Method | Documents Touched in Single Batch |
|---|---|---|
| Record Sale | `SaleRepository.recordSale()` | `sales/{id}` (`set`), `products/{productId}.currentStock` (`increment(-qty)`), `customers/{customerId}` (`totalPurchases`: `increment(+total)`, `pendingAmount`: `increment(total - paid)`) |
| Delete Sale | `SaleRepository.deleteSale()` | `sales/{id}` (`delete`), `products/{productId}.currentStock` (`increment(+qty)`), `customers/{customerId}` (`totalPurchases`: `increment(-total)`, `pendingAmount`: `increment(-(total - paid))`) |
| Record Payment | `PaymentRepository.recordPayment()` | `payments/{id}` (`set`), `customers/{customerId}.pendingAmount` (`increment(-amount)`) |
| Record Purchase | `PurchaseRepository.recordPurchase()` | `purchases/{id}` (`set`), `suppliers/{supplierId}.pendingAmount` (`increment(+balanceDue)` if `> 0`), `products/{productId}` (`currentStock`: `increment(+qty)`, `purchasePrice`: weighted avg cost) |
| Record Supplier Payment | `SupplierRepository.recordSupplierPayment()` | `supplier_payments/{id}` (`set`), `suppliers/{supplierId}.pendingAmount` (`increment(-amount)`) |

### `createdBy` Audit Field

- Sourced from `currentUserIdProvider` (`lib/providers/repository_providers.dart`), returning `FirebaseAuth.instance.currentUser?.uid ?? 'anonymous'`.
- Required constructor parameter on `Sale`, `Payment`, `Purchase`, and `SupplierPayment`.
- Always serialized by `toFirestore()`.

## Error Handling

- **Global uncaught errors (non-web):** `lib/main.dart` wires `FlutterError.onError` and `PlatformDispatcher.instance.onError` to `FirebaseCrashlytics.instance.recordFlutterFatalError` / `recordError(..., fatal: true)` when `!kIsWeb`.
- **Offline read fallback:** `DocumentReferenceOfflineGet.getOfflineSafe()` (`lib/utils/offline_extension.dart`) attempts `Source.cache` first, then falls back to default `get()`. `BackupHelper` and `ExcelExportHelper` follow the same cache-first pattern.
- **Background write errors:** Repositories execute `batch.commit().catchError((e) {})` and single-doc writes with `.catchError((e) {})` to prevent unhandled async rejections and avoid blocking the UI while offline. Trade-off: server-side write rejections (e.g., future security rule denials) are currently swallowed silently.
- **Provider error propagation:** Aggregating providers (`dashboardStatsProvider`, `customerLedgerProvider`, `supplierLedgerProvider`, `recentTransactionsProvider`) check `isLoading` and `hasError` on upstream async values and surface `AsyncValue.loading()` / `AsyncValue.error(...)`.
- **Auth & role errors:** Silent anonymous sign-in in `HomeShell._initSilentAuth()` catches and logs via `debugPrint`. `isAdminProvider` catches errors and defaults to `false`.

## Security & Configuration Notes

- **Development security rules:** `firestore.rules` currently allows open read/write (`allow read, write: if true;`) for dev testing.
- **Firestore location:** `firebase.json` configures default database in `asia-south1`.
- **Indexes:** `firestore.indexes.json` currently has empty `"indexes": []` and `"fieldOverrides": []`.

## Key Abstractions & Minor Discrepancies

- **Repository pattern:** Cleanly isolates Firestore SDK calls from UI widgets. All 6 repositories accept an optional `FirebaseFirestore?` constructor parameter for testability.
- **Derived aggregate views:** `LedgerEntry` (`lib/providers/customer_providers.dart`), `SupplierLedgerEntry` (`lib/providers/supplier_providers.dart`), `CashTransaction` (`lib/providers/payment_providers.dart`), `DashboardStats` (`lib/providers/dashboard_providers.dart`), and `ReportData` (`lib/providers/reports_providers.dart`) are lightweight immutable view-models computed client-side from live streams.
- **Collection name mismatch to be aware of:** `SupplierRepository` (`lib/repositories/supplier_repository.dart`) reads/writes `'supplier_payments'` (snake_case), whereas `ExcelExportHelper` (`lib/utils/excel_export_helper.dart`) queries `'supplierPayments'` (camelCase).
- **Backup coverage note:** `BackupHelper.generateBackupCode()` (`lib/utils/backup_helper.dart`) exports `customers`, `products`, `sales`, `payments`, `purchases`, and `suppliers`, but does not currently include `supplier_payments`.
- **Single-doc read consistency:** `PurchaseRepository.getPurchase()` (`lib/repositories/purchase_repository.dart`) calls `.get()` directly instead of `.getOfflineSafe()` used by the other repositories.
- **Sync indicator stub:** `SyncIndicator` (`lib/widgets/sync_indicator.dart`) currently returns `const SizedBox.shrink()` even though models expose `hasPendingWrites`.

---

*Architecture analysis: 2026-12-20*
