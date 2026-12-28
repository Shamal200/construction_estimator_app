import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';

import '../models/project.dart';

class ProjectService {
  ProjectService({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;
  static const Uuid _uuid = Uuid();

  CollectionReference<Map<String, dynamic>> _projects(String businessId) {
    return _db.collection('businesses').doc(businessId).collection('projects');
  }

  Stream<List<Project>> watchProjects(String businessId) {
    return _projects(businessId).snapshots().map((snapshot) {
      final projects = snapshot.docs
          .map((doc) => Project.fromMap(doc.data()))
          .toList();

      projects.sort(
        (a, b) => a.expectedCompletionDate.compareTo(b.expectedCompletionDate),
      );

      return projects;
    });
  }

  Future<Project> createProject({
    required String businessId,
    required Project project,
  }) async {
    final id = project.id.isEmpty ? _uuid.v4() : project.id;

    final saved = Project(
      id: id,
      name: project.name,
      customerId: project.customerId,
      address: project.address,
      startDate: project.startDate,
      expectedCompletionDate: project.expectedCompletionDate,
      status: project.status,
      description: project.description,
      quotationId: project.quotationId,
      invoiceId: project.invoiceId,
      notes: project.notes,
    );

    await _projects(businessId).doc(id).set(saved.toMap());

    return saved;
  }

  Future<void> updateProject({
    required String businessId,
    required Project project,
  }) async {
    if (project.id.isEmpty) {
      throw ArgumentError('Project ID cannot be empty.');
    }

    await _projects(businessId).doc(project.id).update(project.toMap());
  }

  Future<void> deleteProject({
    required String businessId,
    required String projectId,
  }) {
    return _projects(businessId).doc(projectId).delete();
  }

  Future<Project?> findByQuotation({
    required String businessId,
    required String quotationId,
  }) async {
    if (quotationId.isEmpty) return null;

    final result = await _projects(businessId)
        .where('quotationId', isEqualTo: quotationId)
        .limit(1)
        .get();

    if (result.docs.isEmpty) return null;

    return Project.fromMap(result.docs.first.data());
  }
}
