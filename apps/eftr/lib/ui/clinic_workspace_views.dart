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

class ClinicModuleScreen extends StatefulWidget {
  const ClinicModuleScreen({
    super.key,
    required this.page,
    required this.expert,
    required this.relationships,
    required this.onOpen,
    required this.onRefresh,
    this.compact = false,
    this.selectedId,
  });

  final int page;
  final bool expert;
  final List<Care> relationships;
  final ValueChanged<Care> onOpen;
  final Future<void> Function() onRefresh;
  final bool compact;
  final String? selectedId;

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
        padding: EdgeInsets.all(widget.compact ? 16 : 30),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: widget.compact
                          ? Theme.of(context).textTheme.titleLarge
                          : Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${visible.length} takip',
                      style: const TextStyle(color: muted),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Kayıtları yenile',
                onPressed: widget.onRefresh,
                icon: const Icon(Icons.refresh, size: 21),
              ),
            ],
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
                      hintText: widget.expert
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
          const SizedBox(height: 22),
          if (visible.isEmpty)
            EmptyState(
              all.isEmpty ? emptyTitle : 'Takip bulunamadı',
              all.isEmpty
                  ? emptyDescription
                  : 'Aramayı veya filtreyi değiştirin.',
              icon: all.isEmpty ? emptyIcon : Icons.search_off,
            ),
          for (final group in groups)
            if (group.$2.isNotEmpty) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      group.$1,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  Text(
                    '${group.$2.length}',
                    style: const TextStyle(color: muted),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Divider(height: 1),
              for (final care in group.$2)
                _FollowupRow(
                  care: care,
                  expert: widget.expert,
                  detail: _detail(care),
                  extra: _extra(care),
                  action: action,
                  unread: page == 4 ? care.unread : 0,
                  compact: widget.compact,
                  selected: widget.selectedId == care.id,
                  onOpen: () => widget.onOpen(care),
                ),
              const SizedBox(height: 28),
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
    required this.compact,
    required this.selected,
  });
  final Care care;
  final bool expert;
  final String detail, action;
  final String? extra;
  final int unread;
  final VoidCallback onOpen;
  final bool compact, selected;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, size) {
      final avatar = PersonAvatar(
        name: expert ? care.patient : care.expert,
        userId: care.data[expert ? 'patient_id' : 'expert_id'],
        photoVersion: care
            .data[expert ? 'patient_photo_version' : 'expert_photo_version'],
        size: compact ? 34 : 38,
      );
      final patientName = expert ? care.patient : care.clinic;
      final clinicName = expert ? care.clinic : care.expert;
      final name = Text(
        patientName,
        style: TextStyle(
          fontSize: 14,
          fontWeight: unread > 0 ? FontWeight.w700 : FontWeight.w600,
          color: ink,
        ),
      );
      final indicator = unread > 0
          ? StatusTag('$unread yeni', color: accent)
          : care.closed
          ? const StatusTag('Kapalı')
          : const SizedBox.shrink();
      final info = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          avatar,
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                name,
                Text(
                  clinicName,
                  style: const TextStyle(color: muted, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      );
      if (compact) {
        return Semantics(
          selected: selected,
          button: true,
          label: '$action, $patientName',
          child: Material(
            color: selected ? accentSurface : Colors.white,
            child: InkWell(
              key: ValueKey('module-row-${care.id}'),
              onTap: onOpen,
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
                padding: const EdgeInsets.fromLTRB(10, 14, 8, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: info),
                        indicator,
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 45, top: 5),
                      child: Text(
                        detail,
                        style: TextStyle(
                          color: unread > 0 ? ink : muted,
                          fontWeight: unread > 0
                              ? FontWeight.w600
                              : FontWeight.w400,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    if (extra != null)
                      Padding(
                        padding: const EdgeInsets.only(left: 45, top: 4),
                        child: Text(
                          extra!,
                          style: const TextStyle(color: muted, fontSize: 11),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      }
      final facts = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(detail, style: const TextStyle(fontWeight: FontWeight.w500)),
          if (extra != null) ...[
            const SizedBox(height: 3),
            Text(extra!, style: const TextStyle(color: muted, fontSize: 12)),
          ],
        ],
      );
      final controls = Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          indicator,
          TextButton.icon(
            onPressed: onOpen,
            icon: const Icon(Icons.arrow_outward, size: 17),
            label: Text(action),
          ),
        ],
      );
      return Container(
        key: ValueKey('module-row-${care.id}'),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 15),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: line)),
        ),
        child:
            size.maxWidth < 690 ||
                MediaQuery.textScalerOf(context).scale(14) > 20
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [info, const SizedBox(height: 10), facts, controls],
              )
            : Row(
                children: [
                  Expanded(flex: 4, child: info),
                  const SizedBox(width: 18),
                  Expanded(flex: 4, child: facts),
                  const SizedBox(width: 12),
                  controls,
                ],
              ),
      );
    },
  );
}
