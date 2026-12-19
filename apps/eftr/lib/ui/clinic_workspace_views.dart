import 'package:flutter/material.dart';
import '../domain/models.dart';
import '../domain/worklist.dart';
import 'person_avatar.dart';
import 'theme.dart';

String communicationLabel(Care care) {
  final kind = care.data['last_message_kind'];
  if (kind == null) return 'Henüz ileti yok';
  final own = care.data['last_message_from_self'] == true;
  return kind == 'file'
      ? (own ? 'Dosya gönderdiniz' : 'Dosya paylaşıldı')
      : (own ? 'Mesaj gönderdiniz' : 'Mesaj alındı');
}

List<Care> _conversationOrder(Iterable<Care> cares) => cares.toList()
  ..sort((a, b) {
    final unread = (b.unread > 0 ? 1 : 0).compareTo(a.unread > 0 ? 1 : 0);
    if (unread != 0) return unread;
    final recent = (b.data['last_message_at'] as String? ?? '').compareTo(
      a.data['last_message_at'] as String? ?? '',
    );
    if (recent != 0) return recent;
    return worklistSearchText(
      a.patient,
    ).compareTo(worklistSearchText(b.patient));
  });

class ClinicDashboard extends StatelessWidget {
  const ClinicDashboard({
    super.key,
    required this.relationships,
    required this.onSection,
    required this.onOpen,
  });

  final List<Care> relationships;
  final ValueChanged<int> onSection;
  final void Function(Care, int) onOpen;

  @override
  Widget build(BuildContext context) {
    final active = relationships.where((care) => care.approved).toList();
    final pending = relationships
        .where((care) => care.status == 'pending')
        .length;
    final missingProgram = active
        .where(
          (care) => matchesWorklistFilter(care, WorklistFilter.withoutExercise),
        )
        .length;
    final missingAssessment = active
        .where(
          (care) =>
              matchesWorklistFilter(care, WorklistFilter.withoutAssessment),
        )
        .length;
    final unread = active.fold<int>(0, (sum, care) => sum + care.unread);
    final recent = _conversationOrder(
      active.where(
        (care) => care.unread > 0 || care.data['last_message_at'] != null,
      ),
    ).take(5).toList();

    return ListView(
      padding: const EdgeInsets.all(28),
      children: [
        SectionTitle(
          'Klinik çalışma alanı',
          subtitle: dayLabel(DateTime.now().toIso8601String()),
          action: OutlinedButton.icon(
            onPressed: () => onSection(6),
            icon: const Icon(Icons.people_outline, size: 19),
            label: const Text('Hasta listesi'),
          ),
        ),
        const SizedBox(height: 22),
        Container(
          decoration: BoxDecoration(
            color: workspaceNavy,
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
          child: LayoutBuilder(
            builder: (context, size) {
              final items = [
                ('Aktif takip', active.length, 6),
                ('Bekleyen katılım', pending, 5),
                ('Okunmamış ileti', unread, 4),
                ('Program bekleyen', missingProgram, 2),
              ];
              final columns = size.maxWidth >= 720
                  ? 4
                  : size.maxWidth >= 420
                  ? 2
                  : 1;
              return Wrap(
                children: [
                  for (final item in items)
                    SizedBox(
                      width: size.maxWidth / columns,
                      child: TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.all(18),
                          alignment: Alignment.centerLeft,
                        ),
                        onPressed: () => onSection(item.$3),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.$1,
                              style: const TextStyle(
                                color: Color(0xffd2e4e8),
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              '${item.$2}',
                              style: const TextStyle(
                                fontSize: 34,
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 26),
        LayoutBuilder(
          builder: (context, size) {
            final tasks = Panel(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SectionTitle('Takip gerektiren işler'),
                  const SizedBox(height: 12),
                  _task(
                    Icons.person_add_alt_1_outlined,
                    'Bekleyen katılımlar',
                    pending,
                    5,
                  ),
                  const Divider(height: 1),
                  _task(
                    Icons.fitness_center,
                    'Güncel egzersiz programı olmayan',
                    missingProgram,
                    2,
                  ),
                  const Divider(height: 1),
                  _task(
                    Icons.monitor_heart_outlined,
                    'İlk muayenesi bekleyen',
                    missingAssessment,
                    3,
                  ),
                  const Divider(height: 1),
                  _task(
                    Icons.forum_outlined,
                    'Okunmamış ileti ve dosyalar',
                    unread,
                    4,
                  ),
                ],
              ),
            );
            final inbox = Panel(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionTitle(
                    'Son iletişimler',
                    action: TextButton(
                      onPressed: () => onSection(4),
                      child: const Text('Tümünü aç'),
                    ),
                  ),
                  if (recent.isEmpty)
                    const EmptyState(
                      'Yeni ileti yok',
                      'Hastaların mesajları ve paylaştığı dosyalar burada görünür.',
                      icon: Icons.forum_outlined,
                    ),
                  for (final care in recent)
                    _FollowupRow(
                      care: care,
                      expert: true,
                      detail: communicationLabel(care),
                      extra: care.data['last_message_at'] == null
                          ? null
                          : dayLabel(care.data['last_message_at']),
                      action: 'Mesajları aç',
                      unread: care.unread,
                      onOpen: () => onOpen(care, 4),
                    ),
                ],
              ),
            );
            if (size.maxWidth < 890) {
              return Column(
                children: [tasks, const SizedBox(height: 20), inbox],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: tasks),
                const SizedBox(width: 22),
                Expanded(child: inbox),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _task(IconData icon, String label, int count, int section) => ListTile(
    contentPadding: EdgeInsets.zero,
    minTileHeight: 64,
    leading: Icon(icon, color: muted),
    title: Text(label),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$count',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: count > 0 ? accent : muted,
          ),
        ),
        const SizedBox(width: 8),
        const Icon(Icons.chevron_right, color: muted),
      ],
    ),
    onTap: () => onSection(section),
  );
}

class ClinicModuleScreen extends StatefulWidget {
  const ClinicModuleScreen({
    super.key,
    required this.page,
    required this.expert,
    required this.relationships,
    required this.onOpen,
    required this.onRefresh,
  });

  final int page;
  final bool expert;
  final List<Care> relationships;
  final ValueChanged<Care> onOpen;
  final Future<void> Function() onRefresh;

  @override
  State<ClinicModuleScreen> createState() => _ClinicModuleScreenState();
}

class _ClinicModuleScreenState extends State<ClinicModuleScreen> {
  final search = TextEditingController();
  bool closed = false;
  bool unreadOnly = false;
  String? clinicId;

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  String get title => switch (widget.page) {
    2 => widget.expert ? 'Egzersiz Atama' : 'Egzersizler',
    3 => widget.expert ? 'Muayene ve Ölçümler' : 'Gelişimim',
    4 => 'Mesajlar',
    7 => widget.expert ? 'Öğün Planları' : 'Öğünlerim',
    _ => 'Dosyalar',
  };
  String get action => switch (widget.page) {
    2 || 7 => 'Planı aç',
    3 => widget.expert ? 'Muayeneyi aç' : 'Gelişimi aç',
    4 => 'Konuşmayı aç',
    _ => 'Dosyaları aç',
  };

  @override
  Widget build(BuildContext context) {
    final page = widget.page;
    final all = widget.relationships
        .where(
          (care) =>
              care.canOpen &&
              (page != 2 || care.specialty == 'physiotherapy') &&
              (page != 7 || care.specialty == 'nutrition'),
        )
        .toList();
    final clinics = <String, String>{
      for (final care in all) care.clinicId: care.clinic,
    };
    final selectedClinic = clinics.containsKey(clinicId) ? clinicId : null;
    final scoped = all.where(
      (care) =>
          (closed ? care.closed : care.approved) &&
          (selectedClinic == null || selectedClinic == care.clinicId),
    );
    final visible = findWorklistPatients(
      scoped,
      query: search.text,
      filter: unreadOnly ? WorklistFilter.unread : WorklistFilter.all,
      sort: WorklistSort.name,
    );
    final (String first, String second) = switch (page) {
      2 => ('Program bekleyen', 'Güncel planı bulunan'),
      3 => ('İlk muayenesi bekleyen', 'Muayene geçmişi bulunan'),
      7 => ('Öğün planı bekleyen', 'Öğün planı bulunan'),
      8 => ('Dosya bulunan takipler', 'Henüz dosyası olmayan takipler'),
      _ => ('Konuşmalar', ''),
    };
    bool firstGroup(Care care) => switch (page) {
      2 => (care.data['current_exercise_count'] as int? ?? 0) == 0,
      3 => care.data['last_assessment_at'] == null,
      7 => (care.data['nutrition_plan_count'] as int? ?? 0) == 0,
      8 => (care.data['attachment_count'] as int? ?? 0) > 0,
      _ => true,
    };
    final ordered = page == 4 ? _conversationOrder(visible) : visible;
    final groups = <(String, List<Care>)>[
      (first, ordered.where(firstGroup).toList()),
      if (second.isNotEmpty)
        (second, ordered.where((care) => !firstGroup(care)).toList()),
    ];
    final (emptyTitle, emptyDescription, emptyIcon) = switch (page) {
      2 => (
        'Egzersiz takibi açılmadı',
        widget.expert
            ? 'Hasta katılımı onaylandığında egzersiz programı atayabilirsiniz.'
            : 'Uzmanınızın onayından sonra egzersiz programınız burada açılır.',
        Icons.fitness_center,
      ),
      3 => (
        'Muayene ve ölçüm kaydı yok',
        'Onaylı takip alanında muayene geçmişi ve gelişim ölçümleri açılır.',
        Icons.monitor_heart_outlined,
      ),
      4 => (
        'Henüz konuşma yok',
        'Onaylanan hasta ve uzman eşleşmelerinde mesajlar burada başlar.',
        Icons.forum_outlined,
      ),
      7 => (
        'Öğün takibi açılmadı',
        'Onaylanan beslenme takiplerinde haftalık öğün planları açılır.',
        Icons.restaurant_outlined,
      ),
      _ => (
        'Henüz dosya takibi yok',
        'Onaylı bir takipte paylaşılan rapor ve belgeler burada görünür.',
        Icons.folder_outlined,
      ),
    };

    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          SectionTitle(
            title,
            subtitle: '${visible.length} takip',
            action: IconButton(
              tooltip: 'Kayıtları yenile',
              onPressed: widget.onRefresh,
              icon: const Icon(Icons.refresh),
            ),
          ),
          const SizedBox(height: 20),
          LayoutBuilder(
            builder: (context, size) => Wrap(
              spacing: 12,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: size.maxWidth > 470 ? 340 : size.maxWidth,
                  child: TextField(
                    controller: search,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: widget.expert
                          ? 'Hasta veya klinik ara'
                          : 'Klinik veya uzman ara',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: search.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Aramayı temizle',
                              onPressed: () => setState(search.clear),
                              icon: const Icon(Icons.clear),
                            ),
                    ),
                  ),
                ),
                if (clinics.length > 1)
                  SizedBox(
                    width: size.maxWidth > 470 ? 240 : size.maxWidth,
                    child: DropdownButtonFormField<String>(
                      key: ValueKey(selectedClinic),
                      initialValue: selectedClinic ?? '',
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Klinik'),
                      items: [
                        const DropdownMenuItem(
                          value: '',
                          child: Text('Tüm klinikler'),
                        ),
                        for (final entry in clinics.entries)
                          DropdownMenuItem(
                            value: entry.key,
                            child: Text(
                              entry.value,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (value) =>
                          setState(() => clinicId = value == '' ? null : value),
                    ),
                  ),
                if (page == 4)
                  FilterChip(
                    label: const Text('Okunmamış'),
                    selected: unreadOnly,
                    onSelected: closed
                        ? null
                        : (value) => setState(() => unreadOnly = value),
                  ),
                if (all.any((care) => care.closed))
                  FilterChip(
                    label: const Text('Kapalı takipler'),
                    selected: closed,
                    onSelected: (value) => setState(() {
                      closed = value;
                      unreadOnly = false;
                    }),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 26),
          if (visible.isEmpty)
            Panel(
              child: EmptyState(
                all.isEmpty ? emptyTitle : 'Takip bulunamadı',
                all.isEmpty
                    ? emptyDescription
                    : 'Aramayı veya filtreyi değiştirin.',
                icon: all.isEmpty ? emptyIcon : Icons.search_off,
              ),
            ),
          for (final group in groups)
            if (group.$2.isNotEmpty) ...[
              SectionTitle(group.$1, subtitle: '${group.$2.length} takip'),
              const SizedBox(height: 10),
              Panel(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 6,
                ),
                child: Column(
                  children: [
                    for (final care in group.$2)
                      _FollowupRow(
                        care: care,
                        expert: widget.expert,
                        detail: _detail(care),
                        extra: _extra(care),
                        action: action,
                        unread: page == 4 ? care.unread : 0,
                        onOpen: () => widget.onOpen(care),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],
        ],
      ),
    );
  }

  String _detail(Care care) => switch (widget.page) {
    2 => '${care.data['current_exercise_count'] ?? 0} güncel egzersiz programı',
    3 =>
      (care.data['diagnosis'] as String? ?? '').isEmpty
          ? 'Tanı girilmedi'
          : care.data['diagnosis'] as String,
    4 => communicationLabel(care),
    7 => '${care.data['nutrition_plan_count'] ?? 0} öğün planı',
    _ => '${care.data['attachment_count'] ?? 0} paylaşılan dosya',
  };
  String? _extra(Care care) => switch (widget.page) {
    3 =>
      care.data['last_assessment_at'] == null
          ? 'Henüz muayene yok'
          : dayLabel(care.data['last_assessment_at']),
    4 =>
      care.data['last_message_at'] == null
          ? null
          : dayLabel(care.data['last_message_at']),
    _ => null,
  };
}

class _FollowupRow extends StatelessWidget {
  const _FollowupRow({
    required this.care,
    required this.expert,
    required this.detail,
    required this.extra,
    required this.action,
    required this.unread,
    required this.onOpen,
  });
  final Care care;
  final bool expert;
  final String detail, action;
  final String? extra;
  final int unread;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, size) {
      final info = Row(
        children: [
          PersonAvatar(
            name: expert ? care.patient : care.expert,
            userId: care.data[expert ? 'patient_id' : 'expert_id'],
            photoVersion:
                care.data[expert
                    ? 'patient_photo_version'
                    : 'expert_photo_version'],
            symbol: expert ? care.avatar : null,
            size: 42,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  expert ? care.patient : care.clinic,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  expert ? care.clinic : care.expert,
                  style: const TextStyle(color: muted),
                ),
                const SizedBox(height: 4),
                Text(detail),
                if (extra != null)
                  Text(extra!, style: const TextStyle(color: muted)),
              ],
            ),
          ),
        ],
      );
      final controls = Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (unread > 0) StatusTag('$unread yeni', color: accent),
          if (care.closed) const StatusTag('Kapalı takip'),
          TextButton.icon(
            onPressed: onOpen,
            icon: const Icon(Icons.arrow_forward, size: 18),
            label: Text(action),
          ),
        ],
      );
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: line)),
        ),
        child:
            size.maxWidth < 650 ||
                MediaQuery.textScalerOf(context).scale(14) > 20
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [info, const SizedBox(height: 6), controls],
              )
            : Row(
                children: [
                  Expanded(child: info),
                  const SizedBox(width: 12),
                  controls,
                ],
              ),
      );
    },
  );
}
