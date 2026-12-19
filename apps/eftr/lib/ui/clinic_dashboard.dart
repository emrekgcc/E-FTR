import 'package:flutter/material.dart';

import '../domain/models.dart';
import '../domain/worklist.dart';
import 'clinic_workspace_views.dart';
import 'person_avatar.dart';
import 'theme.dart';

const _attention = Color(0xff96601b);

class ClinicDashboard extends StatefulWidget {
  const ClinicDashboard({
    super.key,
    required this.relationships,
    required this.onSection,
    required this.onOpen,
    required this.onClinicManagement,
    required this.hasClinic,
  });

  final List<Care> relationships;
  final ValueChanged<int> onSection;
  final void Function(Care, int) onOpen;
  final VoidCallback onClinicManagement;
  final bool hasClinic;

  @override
  State<ClinicDashboard> createState() => _ClinicDashboardState();
}

class _ClinicDashboardState extends State<ClinicDashboard> {
  final search = TextEditingController();
  WorklistFilter filter = WorklistFilter.all;
  String? highlighted;

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  bool _matches(Care care, WorklistFilter value) =>
      value == WorklistFilter.all ||
      (value == WorklistFilter.pending
          ? care.status == 'pending'
          : care.approved && matchesWorklistFilter(care, value));

  @override
  Widget build(BuildContext context) {
    final available = widget.relationships
        .where((care) => care.approved || care.status == 'pending')
        .toList();
    final visible = findWorklistPatients(
      available.where((care) => _matches(care, filter)),
      query: search.text,
      filter: WorklistFilter.all,
      sort: WorklistSort.name,
    );
    visible.sort((a, b) {
      final priority = _priority(a).compareTo(_priority(b));
      return priority == 0
          ? worklistSearchText(
              a.patient,
            ).compareTo(worklistSearchText(b.patient))
          : priority;
    });
    final selected =
        visible.where((care) => care.id == highlighted).firstOrNull ??
        visible.firstOrNull;
    final filters = [
      (WorklistFilter.all, 'Tüm takipler'),
      (WorklistFilter.unread, 'Yeni ileti'),
      (WorklistFilter.withoutExercise, 'Egzersiz bekleyen'),
      (WorklistFilter.withoutAssessment, 'Muayene bekleyen'),
      (WorklistFilter.pending, 'Katılım bekleyen'),
    ];
    return LayoutBuilder(
      builder: (context, size) {
        final split =
            size.maxWidth >= 940 &&
            MediaQuery.textScalerOf(context).scale(14) <= 20;
        final queue = ListView(
          padding: EdgeInsets.fromLTRB(
            split ? 32 : 20,
            28,
            split ? 32 : 20,
            24,
          ),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        dayLabel(DateTime.now().toIso8601String()),
                        style: const TextStyle(color: muted, fontSize: 13),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        'Klinik çalışma alanı',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                    ],
                  ),
                ),
                if (split)
                  TextButton.icon(
                    onPressed: () => widget.onSection(6),
                    icon: const Icon(Icons.arrow_outward, size: 17),
                    label: const Text('Hasta listesi'),
                  )
                else
                  IconButton(
                    tooltip: 'Hasta listesi',
                    onPressed: () => widget.onSection(6),
                    icon: const Icon(Icons.arrow_outward, size: 20),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: widget.onClinicManagement,
                  icon: Icon(
                    widget.hasClinic
                        ? Icons.key_outlined
                        : Icons.add_business_outlined,
                    size: 18,
                  ),
                  label: Text(
                    widget.hasClinic ? 'Hasta katılım kodu' : 'Kliniğe katıl',
                  ),
                ),
                if (available.any((care) => care.status == 'pending'))
                  OutlinedButton.icon(
                    onPressed: () => widget.onSection(5),
                    icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                    label: const Text('Katılım isteklerini incele'),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 7,
              runSpacing: 9,
              children: [
                for (final item in filters)
                  _filterButton(
                    item.$1,
                    item.$2,
                    available.where((care) => _matches(care, item.$1)).length,
                  ),
              ],
            ),
            const SizedBox(height: 20),
            TextField(
              controller: search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Hasta, klinik veya tanı ara',
                prefixIcon: const Icon(Icons.search, size: 19),
                suffixIcon: search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Aramayı temizle',
                        onPressed: () => setState(search.clear),
                        icon: const Icon(Icons.clear),
                      ),
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Çalışma listesi',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                Text(
                  '${visible.length} takip',
                  style: const TextStyle(color: muted),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(height: 1),
            if (visible.isEmpty)
              EmptyState(
                available.isEmpty
                    ? 'İlk hasta katılımını bekliyor'
                    : 'Bu listede takip yok',
                available.isEmpty
                    ? 'Katılım isteklerini klinik koduyla oluşturacak hastalar burada görünür.'
                    : 'Farklı bir filtre veya arama seçin.',
                icon: available.isEmpty
                    ? Icons.person_add_alt_1_outlined
                    : Icons.search_off,
              ),
            for (final care in visible)
              _queueRow(care, split && selected?.id == care.id, () {
                if (split) {
                  setState(() => highlighted = care.id);
                } else if (care.canOpen) {
                  widget.onOpen(care, _prioritySection(care));
                } else {
                  widget.onSection(5);
                }
              }),
            if (available.isEmpty)
              Center(
                child: OutlinedButton(
                  onPressed: () => widget.onSection(5),
                  child: const Text('Katılım isteklerine git'),
                ),
              ),
          ],
        );
        return ColoredBox(
          color: Colors.white,
          child: split
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: queue),
                    const VerticalDivider(width: 1),
                    SizedBox(width: 335, child: _inspector(selected)),
                  ],
                )
              : queue,
        );
      },
    );
  }

  Widget _filterButton(WorklistFilter value, String label, int count) {
    final active = filter == value;
    return Semantics(
      selected: active,
      child: OutlinedButton(
        key: ValueKey('clinic-filter-${value.name}'),
        onPressed: () => setState(() {
          filter = value;
          highlighted = null;
        }),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          backgroundColor: active ? ink : Colors.white,
          foregroundColor: active ? Colors.white : ink,
          side: BorderSide(color: active ? ink : line),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        ),
        child: Text('$label  $count'),
      ),
    );
  }

  int _priority(Care care) {
    if (care.status == 'pending') return 0;
    if (care.unread > 0) return 1;
    if (_matches(care, WorklistFilter.withoutAssessment)) return 2;
    if (_matches(care, WorklistFilter.withoutExercise)) return 3;
    return 4;
  }

  int _prioritySection(Care care) => switch (_priority(care)) {
    1 => 4,
    2 => 3,
    3 => 2,
    _ => 6,
  };

  (String, Color, IconData) _status(Care care) => switch (_priority(care)) {
    0 => ('Katılım bekliyor', _attention, Icons.person_add_alt_1_outlined),
    1 => (
      '${care.unread} okunmamış ileti',
      accent,
      Icons.mark_chat_unread_outlined,
    ),
    2 => ('İlk muayene bekliyor', _attention, Icons.monitor_heart_outlined),
    3 => ('Egzersiz programı bekliyor', _attention, Icons.fitness_center),
    _ => ('Aktif takip', muted, Icons.check_circle_outline),
  };

  Widget _avatar(Care care, double size) => PersonAvatar(
    name: care.patient,
    userId: care.data['patient_id'],
    photoVersion: care.data['patient_photo_version'],
    size: size,
  );

  Widget _queueRow(Care care, bool selected, VoidCallback onTap) {
    final (label, color, icon) = _status(care);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? accentSurface : Colors.white,
        child: InkWell(
          key: ValueKey('clinic-queue-${care.id}'),
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(
                  color: selected ? accent : Colors.transparent,
                  width: 3,
                ),
                bottom: const BorderSide(color: line),
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 15),
            child: LayoutBuilder(
              builder: (context, size) {
                final person = Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _avatar(care, 36),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            care.patient,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            care.clinic,
                            style: const TextStyle(color: muted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
                final status = Row(
                  children: [
                    Icon(icon, size: 16, color: color),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        label,
                        style: TextStyle(color: color, fontSize: 13),
                      ),
                    ),
                  ],
                );
                return size.maxWidth < 470 ||
                        MediaQuery.textScalerOf(context).scale(14) > 20
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [person, const SizedBox(height: 9), status],
                      )
                    : Row(
                        children: [
                          Expanded(flex: 5, child: person),
                          const SizedBox(width: 18),
                          Expanded(flex: 4, child: status),
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.chevron_right,
                            size: 19,
                            color: muted,
                          ),
                        ],
                      );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _inspector(Care? care) => ColoredBox(
    color: workspacePaper,
    child: ListView(
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
      children: [
        Text(
          'Hasta dosyası',
          style: const TextStyle(
            color: muted,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 28),
        if (care == null)
          const EmptyState(
            'Takip seçin',
            'Hasta seçildiğinde ilgili işlemler burada açılır.',
          ),
        if (care != null) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _avatar(care, 48),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      care.patient,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(care.clinic, style: const TextStyle(color: muted)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (care.status == 'pending') ...[
            const Text(
              'Katılım isteği onay bekliyor.',
              style: TextStyle(color: _attention),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => widget.onSection(5),
              icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
              label: const Text('İsteği incele'),
            ),
          ] else ...[
            if ((care.data['diagnosis'] as String? ?? '').isNotEmpty)
              Text(
                care.data['diagnosis'],
                style: const TextStyle(color: muted),
              ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () => widget.onOpen(care, 6),
              child: const Text('Hasta dosyasını aç'),
            ),
            const SizedBox(height: 28),
            const Text(
              'Takip durumu',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            const SizedBox(height: 10),
            const Divider(height: 1),
            if (care.specialty == 'physiotherapy')
              _inspectorAction(
                care,
                2,
                Icons.fitness_center,
                'Egzersiz programı',
                '${care.data['current_exercise_count'] ?? 0} güncel program',
              ),
            if (care.specialty == 'nutrition')
              _inspectorAction(
                care,
                7,
                Icons.restaurant_outlined,
                'Öğün planı',
                '${care.data['nutrition_plan_count'] ?? 0} plan',
              ),
            _inspectorAction(
              care,
              3,
              Icons.monitor_heart_outlined,
              'Muayene ve ölçümler',
              care.data['last_assessment_at'] == null
                  ? 'İlk muayene bekliyor'
                  : dayLabel(care.data['last_assessment_at']),
            ),
            _inspectorAction(
              care,
              4,
              Icons.forum_outlined,
              'Mesajlar',
              care.unread > 0
                  ? '${care.unread} okunmamış ileti'
                  : communicationLabel(care),
            ),
            _inspectorAction(
              care,
              8,
              Icons.folder_outlined,
              'Dosyalar',
              '${care.data['attachment_count'] ?? 0} paylaşılan dosya',
            ),
          ],
        ],
      ],
    ),
  );

  Widget _inspectorAction(
    Care care,
    int section,
    IconData icon,
    String title,
    String detail,
  ) => Column(
    children: [
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon, color: muted, size: 20),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
        subtitle: Text(
          detail,
          style: const TextStyle(color: muted, fontSize: 12),
        ),
        trailing: const Icon(Icons.chevron_right, color: muted, size: 18),
        onTap: () => widget.onOpen(care, section),
      ),
      const Divider(height: 1),
    ],
  );
}
