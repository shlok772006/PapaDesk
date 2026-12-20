import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../models/purchase.dart';
import '../utils/offline_extension.dart';

/// Repository for the `purchases` collection.
///
/// recordPurchase() uses a single WriteBatch with FieldValue.increment()
/// to atomically update each product's currentStock.
///
/// NEVER use a Firestore transaction here — transactions fail offline.
/// (AGENTS.md constraint #1, system-design.md §2)
class PurchaseRepository {
  final FirebaseFirestore _firestore;
  late final CollectionReference<Map<String, dynamic>> _purchasesCollection;

  PurchaseRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance {
    _purchasesCollection = _firestore.collection('purchases');
  }

  /// Records a new purchase (stock inward from a supplier).
  ///
  /// In a single [WriteBatch]:
  /// 1. Writes the `purchases` document.
  /// 2. Increments the supplier's pendingAmount by purchase.balanceDue.
  /// 3. For each item: increments the product's `currentStock` by quantity.
  ///
  /// Works offline — queues locally and syncs when connected.
  Future<String> recordPurchase(Purchase purchase) async {
    final batch = _firestore.batch();

    // 1. Create the purchases document.
    final purchaseDocRef = _purchasesCollection.doc();
    batch.set(purchaseDocRef, purchase.toFirestore());

    // 2. Increment the supplier's pendingAmount by balanceDue (if any)
    if (purchase.balanceDue > 0) {
      final supplierRef = _firestore.collection('suppliers').doc(purchase.supplierId);
      batch.update(supplierRef, {
        'pendingAmount': FieldValue.increment(purchase.balanceDue),
      });
    }

    // 3. Increment stock and update Weighted Average Cost for each product.
    // Read cache-only in parallel so offline purchases never block waiting on server.
    final snapshots = await Future.wait(
      purchase.items.map((item) async {
        final productRef = _firestore.collection('products').doc(item.productId);
        try {
          return await productRef.get(const GetOptions(source: Source.cache));
        } catch (e) {
          debugPrint('PurchaseRepository WAC cache miss for ${item.productId}: $e');
          return null;
        }
      }),
    );

    for (var i = 0; i < purchase.items.length; i++) {
      final item = purchase.items[i];
      if (item.quantity <= 0) continue;

      final productRef = _firestore.collection('products').doc(item.productId);
      final productSnapshot = snapshots[i];

      double newAverageCost = item.unitCost;
      if (productSnapshot != null && productSnapshot.exists) {
        final productData = productSnapshot.data();
        if (productData != null) {
          final int oldStock = (productData['currentStock'] as num?)?.toInt() ?? 0;
          final double oldCost = (productData['purchasePrice'] as num?)?.toDouble() ?? 0.0;

          if (oldStock > 0) {
            final double totalOldValue = oldStock * oldCost;
            final double totalNewValue = item.quantity * item.unitCost;
            final int totalStock = oldStock + item.quantity;
            if (totalStock > 0) {
              newAverageCost = (totalOldValue + totalNewValue) / totalStock;
            }
          }
        }
      }

      batch.update(productRef, {
        'currentStock': FieldValue.increment(item.quantity),
        'purchasePrice': newAverageCost,
      });
    }

    // Execute batch commit in the background to prevent network latency from blocking the UI
    batch.commit().catchError((e) {
      debugPrint('PurchaseRepository.recordPurchase failed: $e');
    });
    return purchaseDocRef.id;
  }

  /// Records a cash outflow for a newly created one-off/second-hand product.
  ///
  /// Does NOT increment `currentStock` (already set to 1 when the product is
  /// created) and does NOT update any supplier balance. Offline-safe.
  Future<String> recordOneOffOutflow({
    required String productId,
    required double unitCost,
    required String createdBy,
    String paymentMethod = 'cash',
  }) async {
    final docRef = _purchasesCollection.doc();
    final purchase = Purchase(
      id: docRef.id,
      supplierId: '',
      purchaseDate: DateTime.now(),
      items: [
        PurchaseItem(
          productId: productId,
          quantity: 1,
          unitCost: unitCost,
        ),
      ],
      totalCost: unitCost,
      paidAmount: unitCost,
      paymentMethod: paymentMethod,
      createdBy: createdBy,
    );
    docRef.set(purchase.toFirestore()).catchError((e) {
      debugPrint('PurchaseRepository.recordOneOffOutflow failed: $e');
    });
    return docRef.id;
  }

  /// Returns a live stream of purchases for a specific supplier,
  /// ordered by date (newest first).
  Stream<List<Purchase>> getPurchasesForSupplier(String supplierId) {
    return _purchasesCollection
        .where('supplierId', isEqualTo: supplierId)
        .orderBy('purchaseDate', descending: true)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => Purchase.fromFirestore(doc))
              .toList(),
        );
  }

  /// Returns a live stream of purchases on or after [start] (newest first).
  /// Avoids a frozen upper bound so newly recorded purchases appear immediately.
  Stream<List<Purchase>> getPurchasesSince(DateTime start) {
    return _purchasesCollection
        .where('purchaseDate',
            isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .orderBy('purchaseDate', descending: true)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => Purchase.fromFirestore(doc))
              .toList(),
        );
  }

  /// Returns a live stream of purchases within a date range.
  Stream<List<Purchase>> getPurchasesForDateRange(
      DateTime start, DateTime end) {
    return _purchasesCollection
        .where('purchaseDate',
            isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('purchaseDate', isLessThanOrEqualTo: Timestamp.fromDate(end))
        .orderBy('purchaseDate', descending: true)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => Purchase.fromFirestore(doc))
              .toList(),
        );
  }

  /// Returns a single purchase by ID.
  Future<Purchase?> getPurchase(String id) async {
    final doc = await _purchasesCollection.doc(id).getOfflineSafe();
    if (!doc.exists) return null;
    return Purchase.fromFirestore(doc);
  }
}
