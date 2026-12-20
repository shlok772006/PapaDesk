---
last_mapped_commit: a259f946a2a58e7d701a81d4f39e78187196cd5e
last_mapped_at: 2026-12-20
---
# Testing Patterns

**Analysis Date:** 2026-12-20

## Test Framework & Tooling

- **Framework:** `flutter_test` (Flutter SDK) configured under `dev_dependencies` in `pubspec.yaml`.
- **Linter:** `flutter_lints: ^6.0.0` via `analysis_options.yaml`.
- **Mocking / faking packages:** None installed. Neither `mockito`, `mocktail`, `fake_cloud_firestore`, nor `integration_test` is present in `pubspec.yaml`.
- **Dependency injection readiness:** Repository classes in `lib/repositories/` accept an optional `FirebaseFirestore? firestore` constructor parameter (`CustomerRepository`, `ProductRepository`, `SaleRepository`, `PaymentRepository`, `PurchaseRepository`, `SupplierRepository`), and `lib/providers/repository_providers.dart` exposes `firestoreProvider` and `authProvider` specifically so tests can override them via Riverpod `ProviderScope(overrides: [...])`.

## Test Directory Structure

```text
test/
└── widget_test.dart    # Single placeholder smoke test (10 lines)
```

No `integration_test/` directory or test helper/fixture directories exist.

## Existing Test Coverage

| File | Tests | What It Covers |
|---|---|---|
| `test/widget_test.dart` | 1 (`testWidgets`) | Placeholder smoke test asserting `expect(true, isTrue)`. Contains comment noting real tests should verify repository batched writes and `FieldValue.increment()` against a Firestore emulator. |

**Effective automated test coverage:** **0%** of application logic, models, repositories, providers, utils, and widgets.

## How to Run Tests & Static Analysis

```powershell

# Run all unit/widget tests

flutter test

# Run a specific test file

flutter test test/widget_test.dart

# Run static analyzer

flutter analyze
```

## Coverage Gaps (Prioritized by Risk)

1. **Critical — Repository batched writes & atomic increments (`lib/repositories/`):**
   - `SaleRepository.recordSale()` and `SaleRepository.deleteSale()` — decrementing/restoring `currentStock`, incrementing/reversing `totalPurchases` and `pendingAmount` via `FieldValue.increment()`.
   - `PaymentRepository.recordPayment()` — creating payment doc and decrementing customer `pendingAmount`.
   - `PurchaseRepository.recordPurchase()` — incrementing `currentStock`, updating supplier `pendingAmount` when `balanceDue > 0`, and weighted average cost calculation (`purchasePrice`).
   - `SupplierRepository.recordSupplierPayment()` — creating `supplier_payments` doc and decrementing supplier `pendingAmount`.
   - `CustomerRepository.updateCustomer()` / `ProductRepository.updateProduct()` — verifying aggregate fields are stripped so they cannot be overwritten.
   - `PurchaseRepository.getPurchase()` — currently bypasses `getOfflineSafe()`.
2. **High — Offline-first read/write behavior:**
   - `DocumentReferenceOfflineGet.getOfflineSafe()` (`lib/utils/offline_extension.dart`) — cache-hit path, cache-miss fallback to server, and error rethrow.
   - Fire-and-forget writes returning document IDs immediately without awaiting server response.
3. **High — Model serialization & edge cases (`lib/models/`):**
   - `fromFirestore` / `toFirestore` / `toEditableMap` round-trips, null/missing field defaults, `Product.isLowStock` (including `isOneOff` and `minStock == 0`), `Sale.balanceDue`, `Purchase.balanceDue`, and `SaleItem.fromMap()` legacy `unitCost` fallback.
4. **Medium — Riverpod providers & aggregations (`lib/providers/`):**
   - `dashboardStatsProvider` (`lib/providers/dashboard_providers.dart`).
   - `reportsProvider` (`lib/providers/reports_providers.dart`) — profit calculation using historic `item.purchasePrice` with live product fallback, and top-5 sorting.
   - `customerLedgerProvider` (`lib/providers/customer_providers.dart`) and `supplierLedgerProvider` (`lib/providers/supplier_providers.dart`) — merging and descending date sorting.
   - `recentTransactionsProvider` (`lib/providers/payment_providers.dart`) — combining dues payments, sale payments, and purchase outflows (negative amounts).
5. **Medium — Utility helpers (`lib/utils/`):**
   - `invoice_helper.dart`, `excel_export_helper.dart`, `backup_helper.dart`.
6. **Low — Widget & flow tests (`lib/screens/`, `lib/widgets/`):**
   - `CustomerSelector` search/filtering and empty states (`lib/widgets/customer_selector.dart`).
   - `NewSaleScreen` validation (missing customer, empty cart, zero price, quantity > stock, negative paid amount).

## Firebase / Emulator & Manual Testing Setup

- **No local Firestore emulator configured:** `firebase.json` defines only `firestore` (database `(default)`, location `asia-south1`, `firestore.rules`, `firestore.indexes.json`) and `auth` (`emailPassword: true`). There is no `emulators` block in `firebase.json`.
- **Dev vs. prod separation:** `AGENTS.md` constraint #7 and `architecture.md` mandate that all development and testing use **`smart-business-manager-dev`** and never touch `smart-business-manager-prod`.
- **Current Firestore rules (`firestore.rules`):** Currently set to `allow read, write: if true;` for dev testing (must not be used in production).
- **Project alias:** `.firebaserc` currently has an empty `projects: {}` map.
- **Documented build-first testing order (`AGENTS.md`, `roadmap.md`):**
  1. Build and test the Firestore data layer and repository increment logic in isolation before UI integration.
  2. Test against `smart-business-manager-dev`.
  3. Distribute test builds via **Firebase App Distribution** for operator device verification.
  4. Promote stable builds to **Google Play internal testing track**.
- **Documented test prerequisites to add:** To implement automated repository tests without hitting a live Firebase project, add either a Firestore emulator configuration in `firebase.json` or a mock/fake package (note: `AGENTS.md` requires asking the human before adding any third-party package not listed in `architecture.md` §6).

---
*Testing analysis: 2026-12-20*
