---
last_mapped_commit: a259f946a2a58e7d701a81d4f39e78187196cd5e
last_mapped_at: 2026-12-20
---
# Technical Concerns & Debt Audit

**Analysis Date:** 2026-12-20
**Workspace:** `e:\PROJECTS\PapaDesk`

---

## 1. Security & Access Control

### Critical: Completely Open Firestore Rules

- **File:** `firestore.rules` (lines 4–7)
- **Issue:** Wildcard rule grants unrestricted public access to the entire database:
  ```
  allow read, write: if true;
  ```
- **Risk:** Anyone with the Firebase project ID/endpoint can read, modify, or wipe all business data (customers, sales, payments, products, suppliers, users) without authentication. No operator/admin role separation is enforced server-side.
- **Note:** Must be locked down before pointing at `smart-business-manager-prod` (requires human review per `AGENTS.md` "When to stop and ask the human").

### High: No Real Authentication Gate & Silent Anonymous Fallback

- **Files:** `lib/main.dart` (line 168), `lib/screens/home_shell.dart` (lines 31–43), `lib/providers/repository_providers.dart` (lines 24–27), `lib/providers/auth_providers.dart` (lines 27–37)
- **Issues:**
  - `firebase.json` enables `emailPassword` auth (line 10), but the app launches directly into `HomeShell()` with no login screen or auth gate.
  - `HomeShell._initSilentAuth()` calls `FirebaseAuth.instance.signInAnonymously()` in the background. If it fails (e.g., offline first launch) or hasn't finished yet, `currentUserIdProvider` returns `'anonymous'`.
  - `SettingsScreen` (`lib/screens/settings/settings_screen.dart`, line 37) caches `_userDocRef` once in `initState()` using `user?.uid ?? 'anonymous'`. If anonymous sign-in completes after `SettingsScreen` initializes, settings continue writing to `users/anonymous` rather than the signed-in UID.
  - `lib/providers/role_provider.dart` (lines 5 vs. 12): doc comment claims `getIdTokenResult(true)` force-refreshes custom claims, while the code calls `getIdTokenResult(false)` (cached token for offline compatibility). With anonymous sign-in, no user ever has an `admin` role claim.

### Dev vs. Prod Firebase Project Separation

- **Files:** `AGENTS.md` (line 17), `architecture.md` (lines 61–62), `.firebaserc` (lines 1–5), `lib/firebase_options.dart` (lines 34, 44), `android/app/google-services.json` (line 4)
- **Findings:**
  - Configured project ID is `papadesk-dev` (safe — does **not** touch `smart-business-manager-prod`).
  - However, docs specify `smart-business-manager-dev`, creating a naming mismatch.
  - `.firebaserc` has `"projects": {}` with no dev/prod aliases configured, increasing the risk of accidentally deploying rules/indexes to the wrong project via Firebase CLI.
  - No flavor/environment switching exists between dev and prod builds.

---

## 2. Compliance with `AGENTS.md` Non-Negotiable Constraints

| # | Constraint | Status | Details |
|---|---|---|---|
| 1 | Never use Firestore transactions for `currentStock`, `pendingAmount`, or `totalPurchases` (use `FieldValue.increment()` in `WriteBatch`) | **Pass** | Zero `runTransaction` calls in `lib/`. `SaleRepository.recordSale`/`deleteSale`, `PaymentRepository.recordPayment`, `PurchaseRepository.recordPurchase`, and `SupplierRepository.recordSupplierPayment` all use `WriteBatch` + `FieldValue.increment()`. **Caveat:** `PurchaseRepository.recordPurchase` (lines 45–77) reads `currentStock`/`purchasePrice` via `getOfflineSafe()` to compute weighted average cost (`purchasePrice`), creating a stale-cache overwrite risk across consecutive offline purchases. |
| 2 | Every sale, payment, and purchase write must succeed offline | **Partial** | Core repository writes use fire-and-forget `batch.commit().catchError(...)` so UI is not blocked offline. **Exceptions:** `BackupHelper.restoreBackupJson` (`lib/utils/backup_helper.dart`, lines 109, 116) uses `await batch.commit()`, which hangs waiting for server ack offline. `PurchaseRepository.getPurchase` (`lib/repositories/purchase_repository.dart`, line 119) and `SettingsScreen._loadBusinessInfo` (`lib/screens/settings/settings_screen.dart`, line 50) use `.get()` instead of `.getOfflineSafe()`. |
| 3 | No barcode field or scanning UI in Phase 1 | **Pass** | No barcode fields, scanner imports, or scanning UI exist in `lib/`. Explicitly noted in `lib/models/product.dart` (line 9). |
| 4 | One-sentence non-technical explanation per feature | **Unverified** | Process/documentation constraint; not enforced in code. |
| 5 | UI defaults (large fonts, large tap targets, minimal typing, no jargon) | **Mostly Pass** | `lib/main.dart` sets `bodyLarge: 18`, `bodyMedium: 16`, `titleLarge: 24`, padded inputs (`horizontal: 16, vertical: 16`), and selector widgets (`lib/widgets/customer_selector.dart`, `lib/widgets/supplier_selector.dart`). |
| 6 | `createdBy` required on every `sales`, `payments`, and `purchases` document | **Pass (with caveat)** | All four creation sites (`new_sale_screen.dart:174`, `new_payment_screen.dart:67`, `new_purchase_screen.dart:127`, `supplier_detail_screen.dart:492`) pass `createdBy: userId`. Caveat: `userId` defaults to `'anonymous'` when unauthenticated (`lib/providers/repository_providers.dart:24–27`). Also inconsistent deserialization defaults: `Sale.fromFirestore` (`lib/models/sale.dart:91`) and `Payment.fromFirestore` (`lib/models/payment.dart:38`) default missing `createdBy` to `''`, while `Purchase.fromFirestore` (`lib/models/purchase.dart:72`) and `SupplierPayment.fromFirestore` (`lib/models/supplier_payment.dart:34`) default to `'anonymous'`. |
| 7 | Do not touch `smart-business-manager-prod` during development | **Pass (naming drift)** | App points to `papadesk-dev`, not prod; docs reference `smart-business-manager-dev`. |
| — | No new packages outside `architecture.md` §6 without approval | **Drift** | `pubspec.yaml` includes `image_picker`, `printing`, `share_plus`, `file_picker`, `path_provider`, and `excel`, none of which are listed in `architecture.md` §6. |

---

## 3. Critical Bugs & Fragile Areas

### Data Loss / Empty Export: Collection Name Mismatch in Excel Export

- **Files:** `lib/utils/excel_export_helper.dart` (line 35) vs. `lib/repositories/supplier_repository.dart` (line 54)
- **Bug:** `ExcelExportHelper.exportMonthlyExcel` queries `'supplierPayments'` (camelCase), whereas `SupplierRepository.recordSupplierPayment` and `getSupplierPayments` use `'supplier_payments'` (snake_case).
- **Impact:** The **Supplier Payments** sheet in every generated monthly `.xlsx` export is always empty.

### Data Loss: `supplier_payments` Missing from Backup & Restore

- **File:** `lib/utils/backup_helper.dart` (lines 58–66, 121–126, 149–157)
- **Bug:** Neither `generateBackupCode`, `exportBackupToFile`, nor `restoreBackupJson` includes the `supplier_payments` collection (or `users` settings).
- **Impact:** Restoring from a backup permanently drops all supplier payment history while keeping `suppliers.pendingAmount` at its reduced post-payment balance, breaking ledger reconciliation.

### Silent Error Swallowing on Writes

- **Files:**
  - `lib/repositories/sale_repository.dart` (lines 65–68, 139–141)
  - `lib/repositories/payment_repository.dart` (lines 43–46)
  - `lib/repositories/purchase_repository.dart` (lines 80–83)
  - `lib/repositories/customer_repository.dart` (lines 22, 62, 68)
  - `lib/repositories/product_repository.dart` (lines 23, 62, 67)
  - `lib/repositories/supplier_repository.dart` (lines 20, 42, 47, 63)
  - `lib/screens/onboarding/onboarding_overlay.dart` (line 50)
  - `lib/screens/settings/settings_screen.dart` (line 74)
- **Issue:** Every write uses `.catchError((e) {})` (or a comment-only handler) without logging to Crashlytics or surfacing failures to the operator. If a write fails due to security rules, invalid document ID, or missing parent doc during `batch.update()`, it fails silently while the UI reports success.

### Missing Composite Indexes in `firestore.indexes.json`

- **File:** `firestore.indexes.json` (line 49: `"indexes": []`)
- **Affected Queries:**
  - `sales`: `where('customerId')` + `orderBy('saleDate', descending: true)` (`lib/repositories/sale_repository.dart:74–76`)
  - `payments`: `where('customerId')` + `orderBy('paymentDate', descending: true)` (`lib/repositories/payment_repository.dart:54–56`)
  - `purchases`: `where('supplierId')` + `orderBy('purchaseDate', descending: true)` (`lib/repositories/purchase_repository.dart:89–91`)
  - `supplier_payments`: `where('supplierId')` + `orderBy('paymentDate', descending: true)` (`lib/repositories/supplier_repository.dart:71–73`)
- **Impact:** Deploying to a clean Firebase project (e.g., `smart-business-manager-prod`) will cause these ledger queries to fail with `FAILED_PRECONDITION` until composite indexes are created manually.

### Backup & Export Edge Cases

- **Cache-first collection reads may silently truncate exports:** Both `BackupHelper` (`lib/utils/backup_helper.dart:45–49, 137–141`) and `ExcelExportHelper` (`lib/utils/excel_export_helper.dart:108–112`) call `.get(const GetOptions(source: Source.cache))`. Firestore returns *whatever subset* is cached without throwing, so collections that were only partially queried (e.g., one customer's sales) silently produce incomplete backups/exports.
- **Fragile timestamp deserialization:** `BackupHelper._deserializeValue` (`lib/utils/backup_helper.dart:22–35`) converts any `int` whose key contains `date`, `createdat`, or `updatedat` into a `Timestamp`. Non-timestamp integer fields matching those substrings would be corrupted, while timestamp fields with other names remain integers.
- **Blocking batch commits during restore:** `BackupHelper.restoreBackupJson` (`lib/utils/backup_helper.dart:109, 116`) awaits each 400-doc `batch.commit()`, which hangs offline and leaves partial restores if a later batch fails.
- **No validation or safe cast on backup IDs:** `rawMap.remove('id') as String` (`lib/utils/backup_helper.dart:99`) throws a `TypeError` on malformed backup entries; merge-mode restore (`SetOptions(merge: true)`) never removes stale docs.
- **Duplicate export logic:** `BackupHelper.generateBackupCode()` (lines 38–72) and `BackupHelper.exportBackupToFile()` (lines 130–162) duplicate the same Firestore collection serialization logic.
- **Platform compatibility (`dart:io`):** `lib/utils/backup_helper.dart` (line 2), `lib/utils/excel_export_helper.dart` (line 1), and `lib/screens/settings/settings_screen.dart` (line 7) import `dart:io` and use `getTemporaryDirectory()` / `File`, which will fail on Flutter Web even though `lib/firebase_options.dart` and `web/` are configured. `restoreBackupFromFile` also relies on `result.files.single.path` (null on web) and restricts `allowedExtensions: ['json']`.

### Weighted Average Cost (WAC) Race Condition

- **File:** `lib/repositories/purchase_repository.dart` (lines 45–77)
- **Issue:** `recordPurchase()` awaits `productRef.getOfflineSafe()` sequentially inside the item loop to compute `newAverageCost`, then overwrites `purchasePrice` in the batch.
- **Risk:** Consecutive offline purchases for the same product read stale `currentStock`/`purchasePrice` before the prior queued write syncs, skewing profit calculations in `reportsProvider` (`lib/providers/reports_providers.dart:54–60`).

---

## 4. Technical Debt & Code Organization

### Direct `FirebaseFirestore.instance` Calls Outside Repositories

Bypasses the repository abstraction defined in `architecture.md` §3:

- `lib/screens/onboarding/onboarding_overlay.dart` (line 48)
- `lib/screens/settings/settings_screen.dart` (line 37)
- `lib/utils/backup_helper.dart` (lines 39, 89, 131)
- `lib/utils/excel_export_helper.dart` (line 14)
- `lib/providers/auth_providers.dart` (line 32)

### Workspace Hygiene & Stray Artifacts

- A duplicated git worktree exists inside the workspace at `.kilo/worktrees/wholesale-toucan/`, mirroring the entire repository and risking confusion during searches or edits.
- `PA.pdf` (~2.45 MB) is committed at the repository root.

### Explicit TODO/FIXME/HACK Comments

- Zero case-sensitive `TODO`, `FIXME`, `HACK`, `XXX`, or `WORKAROUND` comments exist in `lib/` or `test/`.

### Stray `debugPrint` Calls

- `lib/screens/home_shell.dart` (line 40)
- `lib/utils/image_picker_helper.dart` (line 28)

---

## 5. Missing Test Coverage

- **File:** `test/widget_test.dart` (lines 1–10)
- **Issue:** Contains only a single placeholder test (`expect(true, isTrue);`).
- **Untested critical paths:**
  - `SaleRepository.recordSale` / `deleteSale` batched writes and `FieldValue.increment()` math
  - `PaymentRepository.recordPayment` balance decrement
  - `PurchaseRepository.recordPurchase` stock increment and WAC calculation
  - `SupplierRepository.recordSupplierPayment` balance decrement
  - `BackupHelper` round-trip serialization/deserialization (including `Timestamp` handling and missing `supplier_payments`)
  - `ExcelExportHelper` sheet generation and collection names
  - `reportsProvider` profit calculation fallback logic
  - Widget tests for any screen or offline UX flow

---

## 6. Performance Bottlenecks & Scaling Risks

- **Unbounded full-collection listeners:**
  - `ProductRepository.getLowStockProducts()` (`lib/repositories/product_repository.dart:49–55`) streams the entire `products` collection and filters client-side.
  - `customersProvider`, `productsProvider`, and `suppliersProvider` load full collections with no pagination or query limit.
  - Acceptable at small catalog scale (hundreds of items), but read costs and memory grow linearly with dataset size.
- **60-second timer invalidation loops:**
  - `recentPaymentsStreamProvider`, `recentSalesStreamProvider`, and `recentPurchasesStreamProvider` (`lib/providers/payment_providers.dart:45–70`) each invalidate themselves every 60 seconds to keep the 30-day window fresh, tearing down and recreating three Firestore snapshot listeners every minute even when idle.
- **Sequential `await` in loop:**
  - `PurchaseRepository.recordPurchase` (`lib/repositories/purchase_repository.dart:45–53`) awaits `getOfflineSafe()` sequentially per line item instead of using `Future.wait`.
- **O(N × M) in-memory joins in `recentTransactionsProvider`:**
  - `lib/providers/payment_providers.dart` (lines 100–145) runs `customers.firstWhere(...)` and `suppliers.firstWhere(...)` inside loops over payments, sales, and purchases rather than building lookup maps (`Map<String, Customer>`).
- **Eager tab mounting via `IndexedStack`:**
  - `HomeShell` (`lib/screens/home_shell.dart:64–67`) keeps all 5 tab screens (`DashboardScreen`, `SalesScreen`, `PaymentsScreen`, `LedgerScreen`, `InventoryScreen`) mounted simultaneously, keeping all their Firestore streams active even when hidden.

---

## 7. Large Files (Maintenance Hotspots)

Files exceeding 400 lines in `lib/`:

| Lines | Bytes | File |
|---:|---:|---|
| 998 | 40,628 | `lib/utils/invoice_helper.dart` (4 PDF generators + 4 text share generators in one class) |
| 664 | 23,195 | `lib/screens/purchases/new_purchase_screen.dart` |
| 618 | 22,123 | `lib/screens/dashboard/dashboard_screen.dart` |
| 568 | 20,631 | `lib/screens/sales/new_sale_screen.dart` |
| 566 | 20,549 | `lib/screens/ledger/customer_detail_screen.dart` |
| 547 | 20,764 | `lib/screens/ledger/supplier_detail_screen.dart` |
| 536 | 18,734 | `lib/screens/settings/settings_screen.dart` |
| 511 | 20,203 | `lib/screens/sales/sales_screen.dart` |
| 464 | 16,506 | `lib/screens/inventory/add_edit_product_screen.dart` |
| 453 | 15,365 | `lib/screens/dashboard/reports_screen.dart` |
| 440 | 17,135 | `lib/screens/purchases/purchases_screen.dart` |
| 404 | 19,596 | `lib/utils/excel_export_helper.dart` |

`lib/utils/invoice_helper.dart` is the largest maintenance hotspot at nearly 1,000 lines, bundling sales invoices, customer ledger statements, purchase bills, and supplier ledger statements (both PDF and plain-text variants) into a single static utility class.

---

*Concerns analysis: 2026-12-20*
