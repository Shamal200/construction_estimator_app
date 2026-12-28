import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';

import '../models/work_schedule_item.dart';

class WorkScheduleService {
  WorkScheduleService({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;
  static const Uuid _uuid = Uuid();

  CollectionReference<Map<String, dynamic>> _schedule(String businessId) {
    return _db
        .collection('businesses')
        .doc(businessId)
        .collection('work_schedule');
  }

  Stream<List<WorkScheduleItem>> watchSchedule(String businessId) {
    return _schedule(businessId).snapshots().map((snapshot) {
      final items = snapshot.docs
          .map((doc) => WorkScheduleItem.fromMap(doc.data()))
          .toList();

      items.sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));

      return items;
    });
  }

  Future<WorkScheduleItem> createItem({
    required String businessId,
    required WorkScheduleItem item,
  }) async {
    final id = item.id.isEmpty ? _uuid.v4() : item.id;

    final saved = WorkScheduleItem(
      id: id,
      title: item.title,
      type: item.type,
      scheduledAt: item.scheduledAt,
      status: item.status,
      projectId: item.projectId,
      notes: item.notes,
    );

    await _schedule(businessId).doc(id).set(saved.toMap());

    return saved;
  }

  Future<void> updateItem({
    required String businessId,
    required WorkScheduleItem item,
  }) async {
    if (item.id.isEmpty) {
      throw ArgumentError('Schedule item ID cannot be empty.');
    }

    await _schedule(businessId).doc(item.id).update(item.toMap());
  }

  Future<void> deleteItem({
    required String businessId,
    required String itemId,
  }) {
    return _schedule(businessId).doc(itemId).delete();
  }
}
