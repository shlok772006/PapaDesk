import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/payment.dart';
import '../models/sale.dart';
import '../models/purchase.dart';
import '../models/supplier_payment.dart';
import 'repository_providers.dart';
import 'customer_providers.dart';
import 'supplier_providers.dart';

enum TransactionType { sale, payment, purchase }

class CashTransaction {
  final String id;
  final String title;
  final String partyName;
  final DateTime date;
  final double amount;
  final TransactionType type;
  final String subtitle;
  final bool hasPendingWrites;

  CashTransaction({
    required this.id,
    required this.title,
    required this.partyName,
    required this.date,
    required this.amount,
    required this.type,
    required this.subtitle,
    this.hasPendingWrites = false,
  });
}

/// Live stream of payments for a specific customer (for ledger view).
final customerPaymentsProvider =
    StreamProvider.family<List<Payment>, String>((ref, customerId) {
  final repo = ref.watch(paymentRepositoryProvider);
  return repo.getPaymentsForCustomer(customerId);
});

DateTime _thirtyDaysAgoStartOfDay() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day).subtract(const Duration(days: 30));
}

/// Stream providers for last 30 days.
/// Uses an open-ended lower-bound query so newly recorded transactions appear immediately.
final recentPaymentsStreamProvider = StreamProvider<List<Payment>>((ref) {
  final repo = ref.watch(paymentRepositoryProvider);
  return repo.getPaymentsSince(_thirtyDaysAgoStartOfDay());
});

final recentSalesStreamProvider = StreamProvider<List<Sale>>((ref) {
  final repo = ref.watch(saleRepositoryProvider);
  return repo.getSalesSince(_thirtyDaysAgoStartOfDay());
});

final recentPurchasesStreamProvider = StreamProvider<List<Purchase>>((ref) {
  final repo = ref.watch(purchaseRepositoryProvider);
  return repo.getPurchasesSince(_thirtyDaysAgoStartOfDay());
});

final recentSupplierPaymentsStreamProvider =
    StreamProvider<List<SupplierPayment>>((ref) {
  final repo = ref.watch(supplierRepositoryProvider);
  return repo.getSupplierPaymentsSince(_thirtyDaysAgoStartOfDay());
});

/// Combined sorted list of cash transactions
/// (sales payments, customer dues payments, paid purchases, and supplier payments).
final recentTransactionsProvider = Provider<AsyncValue<List<CashTransaction>>>((ref) {
  final paymentsAsync = ref.watch(recentPaymentsStreamProvider);
  final salesAsync = ref.watch(recentSalesStreamProvider);
  final purchasesAsync = ref.watch(recentPurchasesStreamProvider);
  final supplierPaymentsAsync = ref.watch(recentSupplierPaymentsStreamProvider);

  final customersAsync = ref.watch(customersProvider);
  final suppliersAsync = ref.watch(suppliersProvider);

  if (paymentsAsync.isLoading ||
      salesAsync.isLoading ||
      purchasesAsync.isLoading ||
      supplierPaymentsAsync.isLoading ||
      customersAsync.isLoading ||
      suppliersAsync.isLoading) {
    return const AsyncValue.loading();
  }

  if (paymentsAsync.hasError) return AsyncValue.error(paymentsAsync.error!, paymentsAsync.stackTrace!);
  if (salesAsync.hasError) return AsyncValue.error(salesAsync.error!, salesAsync.stackTrace!);
  if (purchasesAsync.hasError) return AsyncValue.error(purchasesAsync.error!, purchasesAsync.stackTrace!);
  if (supplierPaymentsAsync.hasError) {
    return AsyncValue.error(supplierPaymentsAsync.error!, supplierPaymentsAsync.stackTrace!);
  }
  if (customersAsync.hasError) return AsyncValue.error(customersAsync.error!, customersAsync.stackTrace!);
  if (suppliersAsync.hasError) return AsyncValue.error(suppliersAsync.error!, suppliersAsync.stackTrace!);

  final payments = paymentsAsync.value ?? [];
  final sales = salesAsync.value ?? [];
  final purchases = purchasesAsync.value ?? [];
  final supplierPayments = supplierPaymentsAsync.value ?? [];
  final customers = customersAsync.value ?? [];
  final suppliers = suppliersAsync.value ?? [];

  // O(1) lookup maps instead of O(N*M) firstWhere scans
  final customerMap = {for (final c in customers) c.id: c.name};
  final supplierMap = {for (final s in suppliers) s.id: s.name};

  final List<CashTransaction> list = [];

  // 1. Customer Dues Payments
  for (final p in payments) {
    list.add(CashTransaction(
      id: p.id,
      title: 'Dues Payment',
      partyName: customerMap[p.customerId] ?? 'Unknown Customer',
      date: p.paymentDate,
      amount: p.amount,
      type: TransactionType.payment,
      subtitle: 'Method: ${p.method.toUpperCase()}',
      hasPendingWrites: p.hasPendingWrites,
    ));
  }

  // 2. Sales Payments (only if paidAmount > 0)
  for (final s in sales) {
    if (s.paidAmount > 0) {
      final itemsSummary = s.items.map((i) => '${i.productName} ×${i.quantity}').join(', ');
      list.add(CashTransaction(
        id: '${s.id}_payment',
        title: 'Sale Payment',
        partyName: customerMap[s.customerId] ?? 'Unknown Customer',
        date: s.saleDate,
        amount: s.paidAmount,
        type: TransactionType.sale,
        subtitle: itemsSummary,
        hasPendingWrites: s.hasPendingWrites,
      ));
    }
  }

  // 3. Purchase Cash Outflows (actual paidAmount, not totalCost)
  for (final pur in purchases) {
    if (pur.paidAmount > 0) {
      final isOneOff = pur.supplierId.isEmpty;
      final itemsSummary = isOneOff
          ? 'One-off item (${pur.paymentMethod.toUpperCase()})'
          : (pur.items.length == 1
              ? 'Product Purchase'
              : '${pur.items.length} items purchased');
      list.add(CashTransaction(
        id: pur.id,
        title: isOneOff ? 'One-Off Purchase' : 'Purchase Outflow',
        partyName: isOneOff
            ? 'One-Off Item'
            : (supplierMap[pur.supplierId] ?? 'Unknown Supplier'),
        date: pur.purchaseDate,
        amount: -pur.paidAmount, // Negative for cash outflow
        type: TransactionType.purchase,
        subtitle: itemsSummary,
        hasPendingWrites: pur.hasPendingWrites,
      ));
    }
  }

  // 4. Supplier Dues Payments
  for (final sp in supplierPayments) {
    if (sp.amount > 0) {
      list.add(CashTransaction(
        id: '${sp.id}_supplier_payment',
        title: 'Supplier Payment',
        partyName: supplierMap[sp.supplierId] ?? 'Unknown Supplier',
        date: sp.paymentDate,
        amount: -sp.amount, // Negative for cash outflow
        type: TransactionType.purchase,
        subtitle: 'Method: ${sp.method.toUpperCase()}',
        hasPendingWrites: sp.hasPendingWrites,
      ));
    }
  }

  // Sort newest first
  list.sort((a, b) => b.date.compareTo(a.date));

  return AsyncValue.data(list);
});
