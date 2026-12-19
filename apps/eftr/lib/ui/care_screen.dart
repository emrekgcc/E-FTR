import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../domain/models.dart';
import '../state/workspace.dart';
import 'assessment_editor.dart';
import 'editors.dart';
import 'measurement_chart.dart';
import 'theme.dart';
import 'person_avatar.dart';
import 'media_viewer.dart';
import 'feedback_history.dart';
import 'care_overview.dart';
import 'care_status_dialogs.dart';
import 'care_transfer_dialogs.dart';
import 'nutrition_plans.dart';
import 'exercise_diagram.dart';
import 'web_link.dart';

const completionLabels = {
  'completed': 'Tamamlandı',
  'partial': 'Kısmen yapıldı',
  'unable': 'Yapılamadı',
};

class CareScreen extends StatefulWidget {
  const CareScreen({
    super.key,
    required this.care,
    this.initialTab = 0,
    this.embeddedSection = false,
    this.onOpenRecord,
    this.onTabChanged,
  });
  final Care care;
  final int initialTab;
  final bool embeddedSection;
  final VoidCallback? onOpenRecord;
  final ValueChanged<int>? onTabChanged;
  @override
  State<CareScreen> createState() => _CareScreenState();
}

class _CareScreenState extends State<CareScreen> {
  late int tab;
  @override
  void initState() {
    super.initState();
    tab = widget.initialTab;
    scroll.addListener(_markIfAtEnd);
    if (tab == 3) _scrollToLatestMessage();
  }

  bool fullHistory = false;
  final scroll = ScrollController();
  String? metricId, method;
  final message = TextEditingController();
  final retry = RetryIdentity();
  final statusRetry = RetryIdentity();
  bool sending = false, transferring = false;
  bool changingStatus = false;
  String? actionError;
  String? _seenMessageId;
  DateTime? _seenAttemptAt;
  bool _seenSucceeded = false;

  @override
  void didUpdateWidget(covariant CareScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.care.closed && widget.care.closed) message.clear();
    if (tab == 3) {
      if (oldWidget.care.messages.lastOrNull?['id'] !=
          widget.care.messages.lastOrNull?['id']) {
        final nearEnd =
            !scroll.hasClients || scroll.position.extentBefore < 160;
        if (nearEnd ||
            widget.care.messages.lastOrNull?['sender_id'] ==
                context.read<Workspace>().account?.id) {
          _scrollToLatestMessage();
        }
      }
      if (oldWidget.care.messages.lastOrNull?['id'] ==
          widget.care.messages.lastOrNull?['id']) {
        _markIfAtEnd();
      }
    }
  }

  void _scrollToLatestMessage() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || tab != 3 || !scroll.hasClients) return;
      if (scroll.position.hasContentDimensions) {
        scroll.jumpTo(scroll.position.minScrollExtent);
        _markIfAtEnd();
      }
    });
  }

  void _markIfAtEnd() {
    if (tab == 3 &&
        scroll.hasClients &&
        scroll.position.hasContentDimensions &&
        scroll.position.extentBefore < 120) {
      markVisibleMessages(widget.care);
    }
  }

  void markVisibleMessages(Care care) {
    if (!care.approved) return;
    final state = context.read<Workspace>();
    final accountId = state.account?.id;
    if (accountId == null) return;
    final latest = care.messages
        .where((entry) => entry['sender_id'] != accountId)
        .lastOrNull;
    if (latest == null) return;
    final id = latest['id'] as String;
    if (_seenMessageId == id &&
        (_seenSucceeded ||
            (_seenAttemptAt != null &&
                DateTime.now().difference(_seenAttemptAt!) <
                    const Duration(seconds: 12)))) {
      return;
    }
    _seenMessageId = id;
    _seenSucceeded = false;
    _seenAttemptAt = DateTime.now();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (tab != 3 || !widget.care.approved) {
        _seenMessageId = null;
        return;
      }
      final ok = await state.write(
        'POST',
        '/v1/relationships/${care.id}/seen',
        {'message_id': id},
      );
      if (mounted && _seenMessageId == id) _seenSucceeded = ok;
    });
  }

  @override
  void dispose() {
    message.dispose();
    scroll.dispose();
    super.dispose();
  }

  void selectTab(int index) {
    setState(() {
      tab = index;
      actionError = null;
    });
    widget.onTabChanged?.call(index);
    if (scroll.hasClients) scroll.jumpTo(0);
    if (index == 3) {
      _scrollToLatestMessage();
    }
  }

  Future<void> openCareEditor(Widget child) =>
      openEditor(context, child, careId: widget.care.id);

  Future<void> send() async {
    if (sending || !widget.care.approved || message.text.trim().isEmpty) return;
    final draft = message.text;
    setState(() {
      sending = true;
      actionError = null;
    });
    final state = context.read<Workspace>();
    final body = <String, dynamic>{'body': draft.trim()};
    final ok = await state.write(
      'POST',
      '/v1/relationships/${widget.care.id}/messages',
      body,
      key: retry.key(body),
    );
    if (!mounted) return;
    setState(() {
      sending = false;
      if (ok) {
        retry.complete();
        if (message.text == draft) message.clear();
      } else {
        actionError = state.error;
      }
    });
  }

  Future<void> upload() async {
    if (transferring || !widget.care.approved) return;
    final state = context.read<Workspace>();
    final careId = widget.care.id;
    final accountId = state.account!.id;
    setState(() {
      transferring = true;
      actionError = null;
    });
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'mp4'],
      );
      if (file == null || !mounted || state.account?.id != accountId) {
        return;
      }
      final length = await file.length();
      if (length == null) {
        throw Exception('Dosyanın boyutu okunamadı. Başka bir dosya seçin.');
      }
      if (length > 25 * 1024 * 1024) {
        throw Exception('Dosya en fazla 25 MB olabilir.');
      }
      final bytes = await file.readAsBytes();
      if (!mounted ||
          state.account?.id != accountId ||
          widget.care.id != careId ||
          !widget.care.approved) {
        return;
      }
      await state.api.upload(careId, file.name, bytes);
      if (!mounted || state.account?.id != accountId) return;
      await state.refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Dosya takip alanında ve konuşmada paylaşıldı.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) setState(() => actionError = e.toString());
    } finally {
      if (mounted) setState(() => transferring = false);
    }
  }

  Future<void> changeStatus() async {
    final care = widget.care;
    final reason = await requestCareStatusReason(context, care.approved);
    if (reason == null || !mounted || widget.care.status != care.status) return;
    setState(() {
      changingStatus = true;
      actionError = null;
    });
    final state = context.read<Workspace>();
    final body = <String, dynamic>{
      'status': care.approved ? 'closed' : 'approved',
      'reason': reason,
      'expected_revision': care.data['status_revision'] ?? 0,
    };
    final ok = await state.write(
      'POST',
      '/v1/relationships/${care.id}/status',
      body,
      key: statusRetry.key(body),
    );
    if (!mounted) return;
    setState(() {
      changingStatus = false;
      if (!ok) actionError = state.error;
    });
  }

  Future<void> download(Json attachment) async {
    final state = context.read<Workspace>();
    setState(() {
      transferring = true;
      actionError = null;
    });
    try {
      final bytes = await state.api.download(attachment['id']);
      if (!mounted) return;
      final path = await FilePicker.saveFile(
        dialogTitle: 'Dosyayı kaydet',
        fileName: attachment['filename'],
        bytes: bytes,
        mimeType: attachment['mime_type'],
      );
      if (mounted && path != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Dosya seçtiğiniz konuma kaydedildi. Paylaşılan cihazlarda dosyayı koruyun.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) setState(() => actionError = e.toString());
    } finally {
      if (mounted) setState(() => transferring = false);
    }
  }

  Future<void> exportFollowup(Care care) async {
    var includeAttachments = false;
    final include = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Takibi dışa aktar'),
          scrollable: true,
          content: SizedBox(
            width: 390,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Paylaşılabilir takip kayıtları bir ZIP dosyasına kaydedilir.',
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: includeAttachments,
                  onChanged: (value) =>
                      update(() => includeAttachments = value == true),
                  title: const Text('Ek dosyaları dahil et'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, includeAttachments),
              child: const Text('Arşivi hazırla'),
            ),
          ],
        ),
      ),
    );
    if (include == null || !mounted) return;
    final state = context.read<Workspace>();
    final accountId = state.account?.id;
    setState(() {
      transferring = true;
      actionError = null;
    });
    try {
      final bytes = await state.api.request(
        'POST',
        '/v1/relationships/${care.id}/export',
        body: {'include_attachments': include},
        asBytes: true,
      );
      if (!mounted || accountId != state.account?.id) return;
      final path = await FilePicker.saveFile(
        dialogTitle: 'Takip arşivini kaydet',
        fileName: 'eftr-takip.zip',
        bytes: bytes,
        mimeType: 'application/zip',
      );
      if (mounted && path != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Takip arşivi kaydedildi.')),
        );
      }
    } catch (failure) {
      if (mounted) setState(() => actionError = failure.toString());
    } finally {
      if (mounted) setState(() => transferring = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<Workspace>();
    final care = widget.care;
    if (tab == 3) return _conversationPane(care, state);
    if (widget.embeddedSection) {
      return _embeddedRecordPane(care, state);
    }
    final isExpert = state.account!.isExpert;
    final canExport = care.canOpen && care.specialty == 'physiotherapy';
    final wide = MediaQuery.sizeOf(context).width >= 900;
    const tabs = [
      'Genel bakış',
      'Programlar',
      'Ölçümler',
      'Mesajlar',
      'Dosyalar',
    ];
    return CustomScrollView(
      controller: scroll,
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            wide ? 28 : 16,
            wide ? 18 : 8,
            wide ? 28 : 16,
            16,
          ),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => state.selectCare(null),
                    icon: const Icon(Icons.arrow_back, size: 17),
                    label: Text(isExpert ? 'Hastalar' : 'Takiplerim'),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PersonAvatar(
                      name: isExpert ? care.patient : care.expert,
                      userId: care.data[isExpert ? 'patient_id' : 'expert_id'],
                      photoVersion:
                          care.data[isExpert
                              ? 'patient_photo_version'
                              : 'expert_photo_version'],
                      symbol: isExpert ? care.avatar : null,
                      size: 44,
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isExpert ? care.patient : care.expert,
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            care.clinic,
                            style: const TextStyle(color: muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (care.closed || isExpert || canExport) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (care.closed)
                        const StatusTag('Kapalı takip · Salt okunur'),
                      if (isExpert &&
                          care.canOpen &&
                          care.specialty == 'physiotherapy')
                        TextButton.icon(
                          onPressed: () => showTransferStart(context, care),
                          icon: const Icon(Icons.swap_horiz),
                          label: Text(
                            care.closed
                                ? 'Kapalı takibi devret'
                                : 'Hasta devri başlat',
                          ),
                        ),
                      if (isExpert && care.canOpen)
                        TextButton.icon(
                          onPressed: changingStatus ? null : changeStatus,
                          icon: Icon(
                            care.closed
                                ? Icons.lock_open
                                : Icons.archive_outlined,
                          ),
                          label: Text(
                            care.closed ? 'Takibi yeniden aç' : 'Takibi kapat',
                          ),
                        ),
                      if (canExport)
                        TextButton.icon(
                          onPressed: transferring
                              ? null
                              : () => exportFollowup(care),
                          icon: const Icon(Icons.download_outlined, size: 18),
                          label: const Text('Takibi dışa aktar'),
                        ),
                      if (isExpert &&
                          (care.data['status_revision'] as int? ?? 0) > 0)
                        TextButton(
                          onPressed: () => showCareStatusHistory(context, care),
                          child: const Text('Durum geçmişi'),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        SliverPersistentHeader(
          pinned: true,
          delegate: _CareTabs(
            extent: MediaQuery.textScalerOf(context).scale(14) + 58,
            horizontalPadding: wide ? 28 : 16,
            tabs: tabs,
            selected: tab,
            onRefresh: () => state.refresh(),
            onSelected: selectTab,
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.all(wide ? 28 : 16),
          sliver: SliverList.list(
            children: [
              if (actionError != null) ...[
                Text(
                  actionError!,
                  style: const TextStyle(color: Color(0xffa33a32)),
                ),
                const SizedBox(height: 16),
              ],
              if (tab == 0)
                CareOverview(
                  care: care,
                  isExpert: isExpert,
                  onPrograms: () => selectTab(1),
                  onMessages: () => selectTab(3),
                  onMetric: (id, source) {
                    metricId = id;
                    method = source;
                    selectTab(2);
                  },
                ),
              if (tab == 1) _programs(care, isExpert),
              if (tab == 2) _measurements(care, isExpert),
              if (tab == 4) _files(care),
            ],
          ),
        ),
      ],
    );
  }

  Widget _programs(Care care, bool isExpert) {
    final today = DateTime.now();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (care.specialty == 'nutrition')
          NutritionPlans(care: care, isExpert: isExpert && care.approved),
        SectionTitle(
          care.specialty == 'nutrition'
              ? 'Günlük takip görevleri'
              : isExpert || care.closed
              ? 'Programlar'
              : 'Bugünün programı',
          subtitle: isExpert || care.closed ? null : dayLabel(dateOnly(today)),
          action: isExpert && care.approved
              ? FilledButton.icon(
                  onPressed: () => openCareEditor(ProgramEditor(care: care)),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Program hazırla'),
                )
              : null,
        ),
        const SizedBox(height: 20),
        if (care.programs.isEmpty)
          const Panel(child: EmptyState('Henüz program yok.', '')),
        ...care.programs.map(
          (program) => Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionTitle(
                    program.title,
                    subtitle:
                        '${dayLabel(program.data['starts_on'])}${program.data['ends_on'] == null ? '' : ' — ${dayLabel(program.data['ends_on'])}'} · Sürüm ${program.revision}',
                    action: isExpert && care.approved
                        ? TextButton.icon(
                            onPressed: () => openCareEditor(
                              ProgramEditor(care: care, program: program),
                            ),
                            icon: const Icon(Icons.edit_outlined, size: 17),
                            label: const Text('Düzenle'),
                          )
                        : null,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final day in program.data['weekdays'])
                        Chip(
                          label: Text(
                            [
                              'Pzt',
                              'Sal',
                              'Çar',
                              'Per',
                              'Cum',
                              'Cmt',
                              'Paz',
                            ][day - 1],
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                  if (records(program.data['history']).length > 1)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => openCareEditor(
                          Column(
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(18),
                                child: Row(
                                  children: [
                                    const Expanded(
                                      child: Text(
                                        'Programın sürüm geçmişi',
                                        style: TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Kapat',
                                      onPressed: () => Navigator.pop(context),
                                      icon: const Icon(Icons.close),
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: ListView(
                                  padding: const EdgeInsets.all(24),
                                  children: records(program.data['history'])
                                      .reversed
                                      .map(
                                        (version) => Padding(
                                          padding: const EdgeInsets.only(
                                            bottom: 20,
                                          ),
                                          child: Panel(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  'Sürüm ${version['revision']} · ${version['title']}',
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                                Text(
                                                  '${dayLabel(version['starts_on'])} · ${version['ends_on'] == null ? 'Bitiş yok' : dayLabel(version['ends_on'])}',
                                                  style: const TextStyle(
                                                    color: muted,
                                                  ),
                                                ),
                                                ...records(
                                                  version['items'],
                                                ).map(
                                                  (item) => Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                          top: 12,
                                                        ),
                                                    child: Text(
                                                      '${item['name']}\n${item['description']}',
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      )
                                      .toList(),
                                ),
                              ),
                            ],
                          ),
                        ),
                        icon: const Icon(Icons.history, size: 17),
                        label: const Text('Önceki sürümleri gör'),
                      ),
                    ),
                  if ((program.data['note'] as String).isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(program.data['note']),
                  ],
                  const SizedBox(height: 18),
                  if (!isExpert && care.approved && !program.scheduled(today))
                    const Padding(
                      padding: EdgeInsets.only(bottom: 14),
                      child: Text(
                        'Bu programda bugün görev planlanmamış.',
                        style: TextStyle(color: muted),
                      ),
                    ),
                  ...program.items.map((item) {
                    final feedbacks = care.completions.where(
                      (entry) =>
                          entry['program_id'] == program.id &&
                          entry['item_id'] == item['id'] &&
                          entry['scheduled_on'] == dateOnly(today),
                    );
                    final previous = feedbacks.isEmpty ? null : feedbacks.first;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: canvas,
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              item['name'],
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 6),
                            if (item['diagram_key'] != null)
                              Align(
                                alignment: Alignment.centerLeft,
                                child: SizedBox(
                                  width: 360,
                                  child: ExerciseDiagram(
                                    movement: item['diagram_key'],
                                    height: 150,
                                  ),
                                ),
                              ),
                            if ((item['video_url'] as String? ?? '').isNotEmpty)
                              Align(
                                alignment: Alignment.centerLeft,
                                child: WebLink(
                                  item['video_url'],
                                  'YouTube videosu',
                                  video: true,
                                ),
                              ),
                            if (item['media_id'] != null)
                              Align(
                                alignment: Alignment.centerLeft,
                                child: OutlinedButton.icon(
                                  onPressed: () => openCareEditor(
                                    MediaViewer(mediaId: item['media_id']),
                                  ),
                                  icon: const Icon(
                                    Icons.play_circle_outline,
                                    size: 18,
                                  ),
                                  label: const Text('İçeriği aç'),
                                ),
                              ),
                            if ((item['description'] as String? ?? '')
                                .isNotEmpty)
                              Text(item['description']),
                            const SizedBox(height: 10),
                            Text(
                              [
                                if (item['sets'] != null) '${item['sets']} set',
                                if (item['repetitions'] != null)
                                  '${item['repetitions']} tekrar',
                                if (item['duration_seconds'] != null)
                                  '${item['duration_seconds']} saniye',
                              ].join(' · '),
                              style: const TextStyle(
                                color: accent,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if ((item['note'] as String? ?? '').isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(
                                  item['note'],
                                  style: const TextStyle(color: muted),
                                ),
                              ),
                            if (!isExpert &&
                                care.approved &&
                                program.scheduled(today)) ...[
                              const SizedBox(height: 14),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: FilledButton.tonalIcon(
                                  onPressed: () => openCareEditor(
                                    FeedbackEditor(
                                      program: program,
                                      item: item,
                                      date: today,
                                      previous: previous,
                                    ),
                                  ),
                                  icon: Icon(
                                    previous == null
                                        ? Icons.check_circle_outline
                                        : Icons.edit_outlined,
                                    size: 18,
                                  ),
                                  label: Text(
                                    previous == null
                                        ? 'Geri bildirim ekle'
                                        : '${completionLabels[previous['state']]} · Düzenle',
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        const SectionTitle('Uygulama geçmişi'),
        const SizedBox(height: 16),
        if (care.completions.any((entry) => entry['pain'] != null))
          FeedbackHistory(care: care),
        if (care.completions.isEmpty)
          const Text(
            'Henüz geri bildirim kaydı yok.',
            style: TextStyle(color: muted),
          ),
        ...(fullHistory
                ? care.completions.reversed
                : care.completions.reversed.take(8))
            .map(
              (entry) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Panel(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${completionLabels[entry['state']]} · ${dayLabel(entry['scheduled_on'])}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        '${care.specialty == 'nutrition' && entry['pain'] == null ? '' : 'Ağrı: ${entry['pain'] == null ? 'Belirtilmedi' : '${entry['pain']}/10'} · '}Program sürümü ${entry['program_revision']}',
                        style: const TextStyle(color: muted),
                      ),
                      Text(
                        historicalItem(care, entry)?['name'] ?? 'Geçmiş görev',
                        style: const TextStyle(color: muted),
                      ),
                      if ((entry['body_area'] as String).isNotEmpty)
                        Text(entry['body_area']),
                      if ((entry['note'] as String).isNotEmpty)
                        Text(entry['note']),
                    ],
                  ),
                ),
              ),
            ),
        if (care.completions.length > 8)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => fullHistory = !fullHistory),
              child: Text(
                fullHistory
                    ? 'Daha az göster'
                    : 'Tüm kayıtlar (${care.completions.length})',
              ),
            ),
          ),
      ],
    );
  }

  Widget _measurements(Care care, bool isExpert) {
    final metrics = care.metrics;
    final metric =
        metrics.where((m) => m['id'] == metricId).firstOrNull ??
        metrics.firstOrNull;
    final id = metric?['id'] as String?;
    final methods = <String>{};
    if (id != null) {
      for (final visit in care.assessments) {
        for (final reading in records(visit['values'])) {
          if (reading['metric_id'] == id) methods.add(reading['method']);
        }
      }
    }
    final selectedMethod = methods.contains(method)
        ? method
        : methods.firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          'Ölçüm ve muayeneler',
          action: isExpert && care.approved
              ? Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: () => openCareEditor(MetricEditor(care: care)),
                      child: const Text('Ölçüt ekle'),
                    ),
                    FilledButton(
                      onPressed: metrics.isEmpty
                          ? null
                          : () => openCareEditor(AssessmentEditor(care: care)),
                      child: const Text('Muayene ekle'),
                    ),
                  ],
                )
              : null,
        ),
        const SizedBox(height: 20),
        if (metrics.isEmpty)
          const Panel(
            child: EmptyState(
              'Henüz ölçüt tanımlanmamış.',
              '',
              icon: Icons.show_chart,
            ),
          ),
        if (metric != null)
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  key: ValueKey('metric-$id'),
                  initialValue: id,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Ölçüt'),
                  items: metrics
                      .map(
                        (entry) => DropdownMenuItem<String>(
                          value: entry['id'],
                          child: Text(
                            '${entry['name']} · ${entry['unit']}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (value) => setState(() {
                    metricId = value;
                    method = null;
                  }),
                ),
                const SizedBox(height: 16),
                if (selectedMethod != null)
                  DropdownButtonFormField<String>(
                    key: ValueKey('$id-$selectedMethod'),
                    initialValue: selectedMethod,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Ölçüm yöntemi',
                    ),
                    items: methods
                        .map(
                          (entry) => DropdownMenuItem(
                            value: entry,
                            child: Text(entry, overflow: TextOverflow.ellipsis),
                          ),
                        )
                        .toList(),
                    onChanged: (value) => setState(() => method = value),
                  ),
                const SizedBox(height: 20),
                MeasurementChart(
                  points: selectedMethod == null
                      ? []
                      : measurementSeries(care, id!, selectedMethod),
                  unit: metric['unit'],
                  minimum: metric['unit'] == '/10'
                      ? (metric['minimum'] as num).toDouble()
                      : null,
                  maximum: metric['unit'] == '/10'
                      ? (metric['maximum'] as num).toDouble()
                      : null,
                ),
              ],
            ),
          ),
        const SizedBox(height: 28),
        const SectionTitle('Muayene geçmişi'),
        const SizedBox(height: 16),
        if (care.assessments.isEmpty)
          const Text(
            'Henüz muayene kaydı yok.',
            style: TextStyle(color: muted),
          ),
        ...care.assessments.reversed.map(
          (visit) => Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${dayLabel(visit['occurred_at'])} · ${DateFormat.Hm().format(DateTime.parse(visit['occurred_at']).toLocal())}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 14),
                  AssessmentContents(
                    record: visit,
                    metrics: metrics,
                    showPrivate: isExpert,
                  ),
                  if (isExpert && visit['can_correct'] == true)
                    Wrap(
                      spacing: 8,
                      children: [
                        if (care.approved)
                          TextButton.icon(
                            onPressed: () => openCareEditor(
                              AssessmentEditor(care: care, previous: visit),
                            ),
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            label: const Text('Muayeneyi düzelt'),
                          ),
                        if ((visit['revision'] as int? ?? 1) > 1)
                          TextButton.icon(
                            onPressed: () =>
                                showAssessmentCorrections(context, care, visit),
                            icon: const Icon(Icons.history, size: 18),
                            label: const Text('Düzeltme geçmişi'),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _embeddedHeader(Care care) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 17),
        child: Row(
          children: [
            PersonAvatar(
              name: care.patient,
              userId: care.data['patient_id'],
              photoVersion: care.data['patient_photo_version'],
              size: 40,
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    care.patient,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  Text(
                    care.clinic,
                    style: const TextStyle(color: muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            OutlinedButton.icon(
              onPressed: widget.onOpenRecord,
              icon: const Icon(Icons.open_in_new, size: 16),
              label: const Text('Hasta dosyası'),
            ),
          ],
        ),
      ),
      const Divider(height: 1),
      if (care.closed)
        const Padding(
          padding: EdgeInsets.fromLTRB(26, 10, 26, 0),
          child: Text(
            'Kapalı takip · Salt okunur',
            style: TextStyle(color: muted),
          ),
        ),
      if (actionError != null)
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            actionError!,
            style: const TextStyle(color: Color(0xffa33a32)),
          ),
        ),
    ],
  );

  Widget _embeddedRecordPane(Care care, Workspace state) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _embeddedHeader(care),
      Expanded(
        child: ListView(
          controller: scroll,
          padding: const EdgeInsets.all(24),
          children: [
            if (tab == 1) _programs(care, state.account!.isExpert),
            if (tab == 2) _measurements(care, state.account!.isExpert),
            if (tab == 4) _files(care),
          ],
        ),
      ),
    ],
  );

  Widget _conversationPane(Care care, Workspace state) => LayoutBuilder(
    builder: (context, size) {
      final compact = size.maxWidth < 600;
      final short = size.maxHeight < 390;
      final messages = care.messages;
      final attachments = {
        for (final file in care.attachments) file['id']: file,
      };
      final otherName = state.account!.isExpert ? care.patient : care.expert;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!short) ...[
            if (widget.embeddedSection)
              _embeddedHeader(care)
            else ...[
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                child: Row(
                  children: [
                    TextButton.icon(
                      onPressed: () => state.selectCare(null),
                      icon: const Icon(Icons.arrow_back, size: 17),
                      label: Text(
                        state.account!.isExpert ? 'Hastalar' : 'Takiplerim',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        otherName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
              ),
              _CareTabStrip(
                extent: MediaQuery.textScalerOf(context).scale(14) + 58,
                horizontalPadding: 8,
                tabs: const [
                  'Genel bakış',
                  'Programlar',
                  'Ölçümler',
                  'Mesajlar',
                  'Dosyalar',
                ],
                selected: tab,
                onRefresh: () => state.refresh(),
                onSelected: selectTab,
              ),
              if (care.closed)
                const Padding(
                  padding: EdgeInsets.all(10),
                  child: Text(
                    'Kapalı takip · Salt okunur',
                    style: TextStyle(color: muted),
                  ),
                ),
              if (actionError != null)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    actionError!,
                    style: const TextStyle(color: Color(0xffa33a32)),
                  ),
                ),
            ],
          ],
          Expanded(
            child: ColoredBox(
              color: Colors.white,
              child: messages.isEmpty
                  ? const Center(
                      child: EmptyState(
                        'Mesaj yok',
                        '',
                        icon: Icons.chat_bubble_outline,
                      ),
                    )
                  : ListView.builder(
                      key: const ValueKey('conversation-history'),
                      controller: scroll,
                      reverse: true,
                      padding: EdgeInsets.symmetric(
                        horizontal: compact ? 12 : 26,
                        vertical: 12,
                      ),
                      itemCount: messages.length,
                      itemBuilder: (_, index) {
                        final entry = messages[messages.length - 1 - index];
                        return _messageRow(
                          entry,
                          attachments[entry['attachment_id']],
                          care,
                          state,
                        );
                      },
                    ),
            ),
          ),
          if (care.approved)
            DecoratedBox(
              decoration: const BoxDecoration(
                color: workspacePaper,
                border: Border(top: BorderSide(color: line)),
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 10 : 22,
                  vertical: compact ? 8 : 14,
                ),
                child: _messageComposer(state, compact: compact, short: short),
              ),
            ),
        ],
      );
    },
  );

  Widget _messageRow(Json entry, Json? file, Care care, Workspace state) {
    final own = entry['sender_id'] == state.account!.id;
    return Align(
      key: ValueKey('message-${entry['id']}'),
      alignment: own ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 530),
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: own ? accentSurface : canvas,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if ((entry['body'] as String).isNotEmpty)
              SelectableText(entry['body']),
            if (file != null)
              OutlinedButton.icon(
                onPressed: transferring ? null : () => download(file),
                icon: const Icon(Icons.attach_file, size: 17),
                label: Text(
                  file['filename'],
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            const SizedBox(height: 7),
            Text(
              '${own ? 'Siz' : entry['sender_name'] ?? (state.account!.isExpert ? care.patient : care.expert)} · ${DateFormat('d MMM, HH:mm', 'tr').format(DateTime.parse(entry['created_at']).toLocal())}',
              style: const TextStyle(color: muted, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  Widget _messageComposer(
    Workspace state, {
    required bool compact,
    required bool short,
  }) {
    final field = TextField(
      key: const ValueKey('message-composer'),
      controller: message,
      maxLines: short ? 2 : 3,
      minLines: 1,
      maxLength: 8000,
      decoration: InputDecoration(
        hintText: 'Mesajınızı yazın…',
        counterText: compact ? '' : null,
      ),
    );
    final attach = compact
        ? IconButton(
            tooltip: 'Dosya ekle',
            onPressed: transferring ? null : upload,
            icon: const Icon(Icons.attach_file),
          )
        : OutlinedButton.icon(
            onPressed: transferring ? null : upload,
            icon: const Icon(Icons.attach_file, size: 18),
            label: const Text('Dosya ekle'),
          );
    final submit = FilledButton(
      onPressed: sending ? null : send,
      child: Text(sending ? 'Bekleyin' : 'Gönder'),
    );
    final inline = compact && MediaQuery.textScalerOf(context).scale(14) <= 20;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (inline)
          Row(
            key: const ValueKey('message-send-action'),
            children: [
              attach,
              Expanded(child: field),
              const SizedBox(width: 6),
              submit,
            ],
          )
        else ...[
          field,
          const SizedBox(height: 6),
          Align(
            key: const ValueKey('message-send-action'),
            alignment: Alignment.centerRight,
            child: Wrap(spacing: 10, runSpacing: 6, children: [attach, submit]),
          ),
        ],
        const SizedBox(height: 6),
        Text(
          !compact && state.notificationAvailable
              ? 'Acil yardım kanalı değildir. Telefon bildirimlerini Profil’den yönetebilirsiniz.'
              : 'Acil yardım kanalı değildir.',
          style: const TextStyle(color: muted, fontSize: 12),
        ),
      ],
    );
  }

  Widget _files(Care care) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          'Takip dosyaları',
          subtitle: care.approved
              ? 'PDF, PNG, JPEG, MP4 · En fazla 25 MB'
              : null,
          action: care.approved
              ? FilledButton.icon(
                  onPressed: transferring ? null : upload,
                  icon: const Icon(Icons.upload_file_outlined, size: 18),
                  label: Text(transferring ? 'İşleniyor…' : 'Dosya ekle'),
                )
              : null,
        ),
        const SizedBox(height: 20),
        if (care.attachments.isEmpty)
          const EmptyState('Henüz dosya yok.', '', icon: Icons.folder_outlined),
        ...care.attachments.map(
          (file) => ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(
              Icons.insert_drive_file_outlined,
              color: accent,
            ),
            title: Text(file['filename']),
            subtitle: Text(
              '${file['uploader_id'] == context.read<Workspace>().account?.id ? 'Siz paylaştınız' : 'Karşı taraf paylaştı'} · ${numberLabel(file['size'] / 1024)} KB',
            ),
            trailing: IconButton(
              tooltip: 'Dosyayı kaydet',
              onPressed: transferring ? null : () => download(file),
              icon: const Icon(Icons.download_outlined),
            ),
          ),
        ),
      ],
    ),
  );
}

class _CareTabs extends SliverPersistentHeaderDelegate {
  _CareTabs({
    required this.extent,
    required this.horizontalPadding,
    required this.tabs,
    required this.selected,
    required this.onSelected,
    required this.onRefresh,
  });
  final double extent, horizontalPadding;
  final List<String> tabs;
  final int selected;
  final ValueChanged<int> onSelected;
  final VoidCallback onRefresh;
  @override
  double get minExtent => extent;
  @override
  double get maxExtent => extent;
  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => _CareTabStrip(
    extent: extent,
    horizontalPadding: horizontalPadding,
    tabs: tabs,
    selected: selected,
    onSelected: onSelected,
    onRefresh: onRefresh,
  );
  @override
  bool shouldRebuild(covariant _CareTabs oldDelegate) => true;
}

class _CareTabStrip extends StatefulWidget {
  const _CareTabStrip({
    required this.extent,
    required this.horizontalPadding,
    required this.tabs,
    required this.selected,
    required this.onSelected,
    required this.onRefresh,
  });
  final double extent, horizontalPadding;
  final List<String> tabs;
  final int selected;
  final ValueChanged<int> onSelected;
  final VoidCallback onRefresh;

  @override
  State<_CareTabStrip> createState() => _CareTabStripState();
}

class _CareTabStripState extends State<_CareTabStrip> {
  final _controller = ScrollController();
  final _selectedKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _revealSelected();
  }

  @override
  void didUpdateWidget(covariant _CareTabStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected ||
        oldWidget.extent != widget.extent) {
      _revealSelected();
    }
  }

  void _revealSelected() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_controller.hasClients) return;
      final target = _selectedKey.currentContext?.findRenderObject();
      if (target != null && target.attached) {
        _controller.position.ensureVisible(target, alignment: .5);
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
    height: widget.extent,
    decoration: const BoxDecoration(
      color: canvas,
      border: Border(bottom: BorderSide(color: line)),
    ),
    padding: EdgeInsets.symmetric(
      horizontal: widget.horizontalPadding,
      vertical: 8,
    ),
    child: Row(
      children: [
        Expanded(
          child: SingleChildScrollView(
            controller: _controller,
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (int index = 0; index < widget.tabs.length; index++)
                  Container(
                    key: widget.selected == index ? _selectedKey : null,
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: widget.selected == index
                              ? accent
                              : Colors.transparent,
                          width: 2,
                        ),
                      ),
                    ),
                    child: TextButton(
                      key: ValueKey('care-tab-$index'),
                      style: TextButton.styleFrom(
                        foregroundColor: widget.selected == index ? ink : muted,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 16,
                        ),
                      ),
                      onPressed: () => widget.onSelected(index),
                      child: Text(
                        widget.tabs[index],
                        style: TextStyle(
                          fontWeight: widget.selected == index
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        IconButton(
          tooltip: 'Takibi yenile',
          onPressed: widget.onRefresh,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
  );
}
