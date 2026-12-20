import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../models/sale.dart';
import '../utils/offline_extension.dart';

/// Repository for the `sales` collection.
///
/// ╔══════════════════════════════════════════════════════════════════╗
/// ║  recordSale() is the MOST CRITICAL method in the entire app.   ║
/// ║  It uses a single WriteBatch with FieldValue.increment() to    ║
/// ║  atomically update stock and customer balances.                 ║
/// ║                                                                ║
/// ║  NEVER use a Firestore transaction here — transactions fail    ║
/// ║  offline, and this app MUST work offline.                      ║
/// ║  (AGENTS.md constraint #1, system-design.md §2)                ║
/// ╚══════════════════════════════════════════════════════════════════╝
class SaleRepository {
  final FirebaseFirestore _firestore;
  late final CollectionReference<Map<String, dynamic>> _salesCollection;

  SaleRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance {
    _salesCollection = _firestore.collection('sales');
  }

  /// Records a new sale.
  ///
  /// In a single [WriteBatch]:
  /// 1. Writes the `sales` document.
  /// 2. For each item: decrements the product's `currentStock` by quantity.
  /// 3. Increments the customer's `totalPurchases` by the total amount.
  /// 4. Increments the customer's `pendingAmount` by (totalAmount - paidAmount).
  ///
  /// No discount field — price adjustments happen per-item via unitPrice.
  ///
  /// This batch queues locally if offline and syncs when connectivity
  /// returns — no data is lost, and the operator sees it as "saved"
  /// immediately.
  Future<String> recordSale(Sale sale) async {
    final batch = _firestore.batch();

    // 1. Create the sales document.
    final saleDocRef = _salesCollection.doc();
    batch.set(saleDocRef, sale.toFirestore());

    // 2. Decrement stock for each product in the sale (aggregate duplicate productIds).
    final qtyByProduct = <String, int>{};
    for (final item in sale.items) {
      qtyByProduct[item.productId] =
          (qtyByProduct[item.productId] ?? 0) + item.quantity;
    }
    for (final entry in qtyByProduct.entries) {
      final productRef = _firestore.collection('products').doc(entry.key);
      batch.update(productRef, {
        'currentStock': FieldValue.increment(-entry.value),
      });
    }

    // 3. Update customer aggregates.
    final pendingIncrease = sale.totalAmount - sale.paidAmount;
    final customerRef =
        _firestore.collection('customers').doc(sale.customerId);

    batch.update(customerRef, {
      'totalPurchases': FieldValue.increment(sale.totalAmount),
      'pendingAmount': FieldValue.increment(pendingIncrease),
    });

    // 4. Commit — works offline, queues locally.
    // Execute batch commit in the background to prevent network latency from blocking the UI
    batch.commit().catchError((e) {
      debugPrint('SaleRepository.recordSale failed: $e');
    });
    return saleDocRef.id;
  }

  /// Returns a live stream of sales for a specific customer,
  /// ordered by date (newest first).
  Stream<List<Sale>> getSalesForCustomer(String customerId) {
    return _salesCollection
        .where('customerId', isEqualTo: customerId)
        .orderBy('saleDate', descending: true)
        .snapshots()
        .map(
          (snapshot) =>
              snapshot.docs.map((doc) => Sale.fromFirestore(doc)).toList(),
        );
  }

  /// Returns a live stream of sales on or after [start] (newest first).
  /// Avoids a frozen upper bound so newly recorded sales appear immediately.
  Stream<List<Sale>> getSalesSince(DateTime start) {
    return _salesCollection
        .where('saleDate', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .orderBy('saleDate', descending: true)
        .snapshots()
        .map(
          (snapshot) =>
              snapshot.docs.map((doc) => Sale.fromFirestore(doc)).toList(),
        );
  }

  /// Returns a live stream of sales within a date range.
  /// Used for reports (weekly, monthly, yearly views).
  Stream<List<Sale>> getSalesForDateRange(DateTime start, DateTime end) {
    return _salesCollection
        .where('saleDate',
            isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('saleDate', isLessThanOrEqualTo: Timestamp.fromDate(end))
        .orderBy('saleDate', descending: true)
        .snapshots()
        .map(
          (snapshot) =>
              snapshot.docs.map((doc) => Sale.fromFirestore(doc)).toList(),
        );
  }

  /// Returns a live stream of today's sales.
  Stream<List<Sale>> getTodaysSales() {
    final now = DateTime.now();
    final startOfDay = DateTime(now.year, now.month, now.day);
    final endOfDay = startOfDay.add(const Duration(days: 1));
    return getSalesForDateRange(startOfDay, endOfDay);
  }

  /// Returns a single sale by ID.
  Future<Sale?> getSale(String id) async {
    final doc = await _salesCollection.doc(id).getOfflineSafe();
    if (!doc.exists) return null;
    return Sale.fromFirestore(doc);
  }

  /// Deletes a sale, reverting inventory stock and customer balances.
  Future<void> deleteSale(Sale sale) async {
    final batch = _firestore.batch();

    // 1. Delete the sale document.
    final saleDocRef = _salesCollection.doc(sale.id);
    batch.delete(saleDocRef);

    // 2. Increment stock back (aggregate duplicate productIds).
    final qtyByProduct = <String, int>{};
    for (final item in sale.items) {
      qtyByProduct[item.productId] =
          (qtyByProduct[item.productId] ?? 0) + item.quantity;
    }
    for (final entry in qtyByProduct.entries) {
      final productRef = _firestore.collection('products').doc(entry.key);
      batch.update(productRef, {
        'currentStock': FieldValue.increment(entry.value),
      });
    }

    // 3. Reverse customer aggregate balances.
    final pendingDecrease = sale.totalAmount - sale.paidAmount;
    final customerRef = _firestore.collection('customers').doc(sale.customerId);
    batch.update(customerRef, {
      'totalPurchases': FieldValue.increment(-sale.totalAmount),
      'pendingAmount': FieldValue.increment(-pendingDecrease),
    });

    // 4. Commit batch in background.
    batch.commit().catchError((e) {
      debugPrint('SaleRepository.deleteSale(${sale.id}) failed: $e');
    });
  }
}
