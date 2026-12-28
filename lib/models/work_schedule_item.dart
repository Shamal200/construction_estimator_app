class WorkScheduleItem {
  const WorkScheduleItem({
    required this.id,
    required this.title,
    required this.type,
    required this.scheduledAt,
    required this.status,
    this.projectId = '',
    this.notes = '',
  });

  final String id;
  final String title;
  final String type;
  final DateTime scheduledAt;
  final String status;
  final String projectId;
  final String notes;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'type': type,
      'scheduledAt': scheduledAt.toIso8601String(),
      'status': status,
      'projectId': projectId,
      'notes': notes,
    };
  }

  factory WorkScheduleItem.fromMap(Map<String, dynamic> map) {
    return WorkScheduleItem(
      id: map['id'] as String? ?? '',
      title: map['title'] as String? ?? '',
      type: map['type'] as String? ?? 'Other',
      scheduledAt:
          DateTime.tryParse(map['scheduledAt'] as String? ?? '') ??
          DateTime.now(),
      status: map['status'] as String? ?? 'Scheduled',
      projectId: map['projectId'] as String? ?? '',
      notes: map['notes'] as String? ?? '',
    );
  }
}
