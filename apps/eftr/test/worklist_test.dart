import 'package:eftr/domain/models.dart';
import 'package:eftr/domain/worklist.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final patients = [
    Care.fromJson({
      'id': 'ayse',
      'patient_name': 'Ayşe Işık',
      'expert_name': 'Örnek Fizyoterapist',
      'clinic_name': 'Denge',
      'diagnosis': 'Diz ağrısı',
      'specialty': 'physiotherapy',
      'unread': 2,
      'current_exercise_count': 0,
      'last_assessment_at': '2026-12-10T10:00:00+03:00',
      'requested_at': '2026-11-30T09:00:00+03:00',
    }),
    Care.fromJson({
      'id': 'deniz',
      'patient_name': 'Deniz Öztürk',
      'expert_name': 'Örnek Fizyoterapist',
      'clinic_name': 'Denge',
      'specialty': 'physiotherapy',
      'current_exercise_count': 1,
      'requested_at': '2026-12-12T09:00:00+03:00',
    }),
    Care.fromJson({
      'id': 'elif',
      'patient_name': 'Elif Demir',
      'expert_name': 'Örnek Diyetisyen',
      'clinic_name': 'Rota',
      'specialty': 'nutrition',
      'current_exercise_count': 0,
      'last_assessment_at': '2026-12-13T10:00:00+03:00',
      'requested_at': '2026-12-04T09:00:00+03:00',
    }),
  ];

  List<String> visible({
    String query = '',
    WorklistFilter filter = WorklistFilter.all,
    WorklistSort sort = WorklistSort.recentAssessment,
  }) => findWorklistPatients(
    patients,
    query: query,
    filter: filter,
    sort: sort,
  ).map((care) => care.id).toList();

  test('Worklist matches Turkish names and clinical terms across words', () {
    expect(visible(query: '  ISIK   diz  '), ['ayse']);
    expect(visible(query: 'ÖZTÜRK denge'), ['deniz']);
    expect(visible(query: 'rota ayse'), isEmpty);
  });

  test('Worklist filters account for missing assessments and FTR scope', () {
    expect(visible(filter: WorklistFilter.unread), ['ayse']);
    expect(visible(filter: WorklistFilter.withoutAssessment), ['deniz']);
    expect(visible(filter: WorklistFilter.withoutExercise), ['ayse']);
  });

  test('Worklist sorts by clinical recency, name and request date', () {
    expect(visible(), ['elif', 'ayse', 'deniz']);
    expect(visible(sort: WorklistSort.name), ['ayse', 'deniz', 'elif']);
    expect(visible(sort: WorklistSort.newRequest), ['deniz', 'elif', 'ayse']);
  });
}
