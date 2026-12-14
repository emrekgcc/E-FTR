import 'models.dart';

enum WorklistFilter {
  all,
  unread,
  withoutAssessment,
  withoutExercise,
  pending,
  closed,
}

enum WorklistSort { recentAssessment, name, newRequest }

String worklistSearchText(String text) => text
    .toLowerCase()
    .replaceAll('ı', 'i')
    .replaceAll('\u0307', '')
    .replaceAll('ç', 'c')
    .replaceAll('ğ', 'g')
    .replaceAll('ö', 'o')
    .replaceAll('ş', 's')
    .replaceAll('ü', 'u');

bool matchesWorklistFilter(Care care, WorklistFilter filter) =>
    switch (filter) {
      WorklistFilter.all => true,
      WorklistFilter.unread => care.unread > 0,
      WorklistFilter.withoutAssessment =>
        care.data['last_assessment_at'] == null,
      WorklistFilter.withoutExercise =>
        care.specialty == 'physiotherapy' &&
            care.data['current_exercise_count'] == 0,
      WorklistFilter.pending => care.status == 'pending',
      WorklistFilter.closed => care.closed,
    };

List<Care> findWorklistPatients(
  Iterable<Care> patients, {
  required String query,
  required WorklistFilter filter,
  required WorklistSort sort,
}) {
  final normalized = worklistSearchText(query.trim());
  final words = normalized.isEmpty
      ? const <String>[]
      : normalized.split(RegExp(r'\s+'));
  final visible = patients.where((care) {
    if (!matchesWorklistFilter(care, filter)) return false;
    if (words.isEmpty) return true;
    final text = worklistSearchText(
      '${care.patient} ${care.expert} ${care.clinic} ${care.data['diagnosis'] ?? ''}',
    );
    return words.every(text.contains);
  }).toList();
  int newestFirst(Care first, Care second, String field) {
    final a = DateTime.tryParse(first.data[field] as String? ?? '');
    final b = DateTime.tryParse(second.data[field] as String? ?? '');
    if (a == null) return b == null ? 0 : 1;
    if (b == null) return -1;
    return b.compareTo(a);
  }

  return visible..sort((a, b) {
    final byName = worklistSearchText(
      a.patient,
    ).compareTo(worklistSearchText(b.patient));
    final order = switch (sort) {
      WorklistSort.recentAssessment => newestFirst(a, b, 'last_assessment_at'),
      WorklistSort.name => byName,
      WorklistSort.newRequest => newestFirst(a, b, 'requested_at'),
    };
    if (order != 0) return order;
    if (byName != 0) return byName;
    return a.id.compareTo(b.id);
  });
}
