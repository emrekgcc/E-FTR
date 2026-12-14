typedef Json = Map<String, dynamic>;

List<Json> records(dynamic value) => (value as List? ?? [])
    .map((e) => Map<String, dynamic>.from(e as Map))
    .toList();

class Account {
  const Account({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.avatar = 'leaf',
    this.height,
    this.photoVersion,
    this.emailVerified = false,
  });
  factory Account.fromJson(Json json) => Account(
    id: json['id'],
    name: json['name'],
    email: json['email'],
    role: json['role'],
    avatar: json['avatar'] ?? 'leaf',
    height: (json['height_cm'] as num?)?.toDouble(),
    photoVersion: json['photo_version'],
    emailVerified: json['email_verified'] == true,
  );
  final String id, name, email, role, avatar;
  final double? height;
  final String? photoVersion;
  final bool emailVerified;
  bool get isExpert => role == 'expert';
}

class Care {
  Care.fromJson(this.data);
  final Json data;
  String get id => data['id'];
  String get status => data['status'];
  String get clinicId => data['clinic_id'];
  String get clinic => data['clinic_name'];
  String get patient => data['patient_name'];
  String get expert => data['expert_name'];
  String get specialty => data['specialty'];
  String get avatar => data['avatar'] ?? 'leaf';
  int get unread => data['unread'] ?? 0;
  bool get approved => status == 'approved';
  bool get closed => status == 'closed';
  bool get canOpen => approved || closed;
  List<Program> get programs =>
      records(data['programs']).map(Program.fromJson).toList();
  List<Json> get metrics => records(data['metrics']);
  List<Json> get assessments => records(data['assessments']);
  List<Json> get completions => records(data['completions']);
  List<Json> get messages => records(data['messages']);
  List<Json> get attachments => records(data['attachments']);
  List<Json> get nutritionPlans => records(data['nutrition_plans']);
}

class Program {
  Program.fromJson(this.data);
  final Json data;
  String get id => data['id'];
  String get title => data['title'];
  int get revision => data['revision'];
  List<Json> get items => records(data['items']);
  bool scheduled(DateTime date) {
    final day =
        '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    return data['active'] == true &&
        day.compareTo(data['starts_on']) >= 0 &&
        (data['ends_on'] == null || day.compareTo(data['ends_on']) <= 0) &&
        (data['weekdays'] as List).contains(date.weekday);
  }
}

class MeasurementPoint {
  const MeasurementPoint(this.date, this.value, this.method);
  final DateTime date;
  final double? value;
  final String method;
}

List<MeasurementPoint> measurementSeries(
  Care care,
  String metricId,
  String method,
) {
  final result = <MeasurementPoint>[];
  for (final visit in care.assessments) {
    for (final reading in records(visit['values'])) {
      if (reading['metric_id'] == metricId && reading['method'] == method) {
        result.add(
          MeasurementPoint(
            DateTime.parse(visit['occurred_at']).toLocal(),
            (reading['value'] as num?)?.toDouble(),
            method,
          ),
        );
      }
    }
  }
  result.sort((a, b) => a.date.compareTo(b.date));
  return result;
}
