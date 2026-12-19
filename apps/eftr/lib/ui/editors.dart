import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../data/api.dart';
import '../domain/models.dart';
import '../state/workspace.dart';
import 'theme.dart';
import 'media_viewer.dart';
import 'exercise_diagram.dart';
import 'exercise_picker.dart';
import 'exercise_template_dialogs.dart';
import 'web_link.dart';
import 'care_dialog_guard.dart';

class RetryIdentity {
  String? _body;
  String _key = mutationId();
  String key(Json body) {
    final encoded = jsonEncode(body);
    if (_body != null && encoded != _body) _key = mutationId();
    _body = encoded;
    return _key;
  }

  void complete() {
    _body = null;
    _key = mutationId();
  }
}

Future<void> openEditor(BuildContext context, Widget child, {String? careId}) =>
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        final dialog = Dialog(
          insetPadding: EdgeInsets.all(
            MediaQuery.sizeOf(context).width < 600 ? 10 : 36,
          ),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: child is ProgramEditor ? 1240 : 820,
              maxHeight: 900,
            ),
            child: child,
          ),
        );
        return careId == null
            ? dialog
            : CareDialogGuard(careId: careId, child: dialog);
      },
    );

class EditorFrame extends StatelessWidget {
  const EditorFrame({
    super.key,
    required this.title,
    required this.child,
    required this.onSave,
    required this.saving,
    this.error,
    this.sidePanel,
  });
  final Widget? sidePanel;
  final String title;
  final Widget child;
  final VoidCallback onSave;
  final bool saving;
  final String? error;
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 12, 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: 'Kapat',
                onPressed: saving ? null : () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: LayoutBuilder(
            builder: (context, size) {
              final content = SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: child,
              );
              if (sidePanel == null || size.maxWidth < 940) return content;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(width: 390, child: sidePanel),
                  const VerticalDivider(width: 1),
                  Expanded(child: content),
                ],
              );
            },
          ),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            child: Text(
              error!,
              style: const TextStyle(color: Color(0xffa33a32)),
            ),
          ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(context),
                child: const Text('Vazgeç'),
              ),
              const SizedBox(width: 12),
              FilledButton(
                onPressed: saving ? null : onSave,
                child: Text(saving ? 'Kaydediliyor…' : 'Kaydet'),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class DraftItem {
  DraftItem({
    this.id,
    this.mediaId,
    this.exerciseId,
    this.diagramKey,
    this.sourceUrl = '',
    String videoUrl = '',
    String name = '',
    String description = '',
    int? sets,
    int? repetitions,
    int? duration,
    String note = '',
  }) : name = TextEditingController(text: name),
       description = TextEditingController(text: description),
       sets = TextEditingController(text: sets?.toString() ?? ''),
       repetitions = TextEditingController(text: repetitions?.toString() ?? ''),
       duration = TextEditingController(text: duration?.toString() ?? ''),
       note = TextEditingController(text: note),
       video = TextEditingController(text: videoUrl);
  factory DraftItem.fromProgram(Json item) => DraftItem(
    id: item['id'],
    mediaId: item['media_id'],
    exerciseId: item['exercise_id'],
    diagramKey: item['diagram_key'],
    sourceUrl: item['source_url'] ?? '',
    videoUrl: item['video_url'] ?? '',
    name: item['name'],
    description: item['description'] ?? '',
    sets: item['sets'],
    repetitions: item['repetitions'],
    duration: item['duration_seconds'],
    note: item['note'] ?? '',
  );

  final String? id, diagramKey;
  String? exerciseId;
  final String sourceUrl;
  String? mediaId;
  final libraryRetry = RetryIdentity();
  final TextEditingController name,
      description,
      sets,
      repetitions,
      duration,
      note,
      video;
  bool get isBlank =>
      exerciseId == null &&
      mediaId == null &&
      [
        name,
        description,
        sets,
        repetitions,
        duration,
        note,
        video,
      ].every((controller) => controller.text.trim().isEmpty);

  Json serialize() => {
    'id': id,
    'name': name.text.trim(),
    'description': description.text.trim(),
    'sets': int.tryParse(sets.text),
    'repetitions': int.tryParse(repetitions.text),
    'duration_seconds': int.tryParse(duration.text),
    'note': note.text.trim(),
    'media_id': mediaId,
    'exercise_id': exerciseId,
    'diagram_key': diagramKey,
    'source_url': sourceUrl,
    'video_url': video.text.trim(),
  };
  void dispose() {
    for (final c in [
      name,
      description,
      sets,
      repetitions,
      duration,
      note,
      video,
    ]) {
      c.dispose();
    }
  }
}

class ProgramEditor extends StatefulWidget {
  const ProgramEditor({super.key, required this.care, this.program});
  final Care care;
  final Program? program;
  @override
  State<ProgramEditor> createState() => _ProgramEditorState();
}

class _ProgramEditorState extends State<ProgramEditor> {
  final form = GlobalKey<FormState>();
  final title = TextEditingController();
  final note = TextEditingController();
  final retry = RetryIdentity();
  final templateRetry = RetryIdentity();
  final items = <DraftItem>[];
  DateTime start = DateTime.now(),
      end = DateTime.now().add(const Duration(days: 28));
  Set<int> days = {1, 2, 3, 4, 5, 6, 7};
  String kind = 'exercise';
  List<Json> library = [];
  List<Json> mediaLibrary = [];
  String libraryQuery = '';
  bool uploading = false;
  bool saving = false;
  String? error;
  String get templatePath =>
      '/v1/clinics/${widget.care.clinicId}/exercise-templates';

  @override
  void initState() {
    super.initState();
    kind = widget.care.specialty == 'nutrition' ? 'nutrition' : 'exercise';
    final program = widget.program;
    if (program != null) {
      title.text = program.title;
      note.text = program.data['note'];
      kind = program.data['kind'];
      start = DateTime.parse(program.data['starts_on']);
      end = DateTime.parse(program.data['ends_on'] ?? dateOnly(end));
      days = (program.data['weekdays'] as List).cast<int>().toSet();
      items.addAll(program.items.map(DraftItem.fromProgram));
    } else {
      items.add(DraftItem());
    }
    loadLibrary();
  }

  Future<void> loadLibrary() async {
    final api = context.read<Workspace>().api;
    try {
      final result = await api.request(
        'GET',
        '/v1/exercises?clinic_id=${widget.care.clinicId}',
      );
      if (mounted) setState(() => library = records(result));
      final media = await api.request(
        'GET',
        '/v1/clinics/${widget.care.clinicId}/media',
      );
      if (mounted) setState(() => mediaLibrary = records(media));
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Kütüphane yüklenemedi. Kendi içeriğinizi yine de ekleyebilirsiniz.',
        );
      }
    }
  }

  void addLibraryItem(Json item) {
    if (items.length >= 40 || saving || uploading) return;
    setState(() {
      if (items.length == 1 && items.first.isBlank) {
        items.removeAt(0).dispose();
      }
      items.add(
        DraftItem(
          name: item['name'],
          description: item['description'],
          mediaId: item['media_id'],
          exerciseId: item['id'],
          diagramKey: item['diagram_key'],
          sourceUrl: item['source_url'] ?? '',
          videoUrl: item['video_url'] ?? '',
        ),
      );
    });
  }

  Widget inlineLibrary() => ColoredBox(
    color: canvas,
    child: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Hareket kütüphanesi',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              TextField(
                decoration: const InputDecoration(
                  hintText: 'Hareket veya bölge ara',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (v) => setState(() => libraryQuery = v),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            children: [
              for (final item in library.where(
                (i) => '${i['name']} ${i['body_region'] ?? ''}'
                    .toLowerCase()
                    .contains(libraryQuery.toLowerCase()),
              ))
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Draggable<Json>(
                    data: item,
                    feedback: Material(
                      elevation: 4,
                      borderRadius: BorderRadius.circular(10),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(item['name']),
                      ),
                    ),
                    child: Panel(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (item['diagram_key'] != null)
                            ExerciseDiagram(
                              movement: item['diagram_key'],
                              height: 110,
                            ),
                          const SizedBox(height: 10),
                          Text(
                            item['name'],
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            item['body_region'] ?? 'Klinik içeriği',
                            style: const TextStyle(color: muted, fontSize: 12),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              if ((item['video_url'] as String? ?? '')
                                  .isNotEmpty)
                                WebLink(
                                  item['video_url'],
                                  'Video',
                                  video: true,
                                ),
                              FilledButton.icon(
                                onPressed:
                                    saving || uploading || items.length >= 40
                                    ? null
                                    : () => addLibraryItem(item),
                                icon: const Icon(Icons.add, size: 17),
                                label: const Text('Ekle'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );

  Future<void> chooseExercises() async {
    final chosen = await pickExercises(context, library);
    if (chosen == null || !mounted) return;
    setState(() {
      if (items.length == 1 && items.first.isBlank) {
        items.removeAt(0).dispose();
      }
      for (final item in chosen.take(40 - items.length)) {
        items.add(
          DraftItem(
            name: item['name'],
            description: item['description'],
            mediaId: item['media_id'],
            exerciseId: item['id'],
            diagramKey: item['diagram_key'],
            sourceUrl: item['source_url'] ?? '',
            videoUrl: item['video_url'] ?? '',
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    title.dispose();
    note.dispose();
    for (final item in items) {
      item.dispose();
    }
    super.dispose();
  }

  Future<void> chooseDate(bool first) async {
    final chosen = await showDatePicker(
      context: context,
      initialDate: first ? start : end,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
    );
    if (chosen != null) {
      setState(() {
        if (first) {
          start = chosen;
          if (end.isBefore(start)) end = start;
        } else {
          end = chosen;
        }
      });
    }
  }

  Future<void> addMedia(DraftItem item) async {
    final state = context.read<Workspace>();
    final accountId = state.account!.id;
    setState(() {
      uploading = true;
      error = null;
    });
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'mp4'],
      );
      if (file == null || !mounted || state.account?.id != accountId) return;
      final length = await file.length();
      if (length == null || length > 25 * 1024 * 1024) {
        throw Exception('En fazla 25 MB görsel veya MP4 video seçin.');
      }
      final bytes = await file.readAsBytes();
      if (!mounted || state.account?.id != accountId || !items.contains(item)) {
        return;
      }
      final media = await state.api.upload(
        widget.care.clinicId,
        file.name,
        bytes,
        library: true,
      );
      if (mounted && items.contains(item)) {
        setState(() {
          mediaLibrary.add(media);
          item.mediaId = media['id'];
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => uploading = false);
    }
  }

  Future<void> saveLibrary(DraftItem item) async {
    if (item.name.text.trim().length < 2 ||
        item.description.text.trim().length < 2) {
      setState(
        () => error =
            'Kütüphaneye eklemek için hareket adı ve açıklamasını girin.',
      );
      return;
    }
    final api = context.read<Workspace>().api;
    final body = <String, dynamic>{
      'clinic_id': widget.care.clinicId,
      'name': item.name.text.trim(),
      'description': item.description.text.trim(),
      'media_id': item.mediaId,
      'video_url': item.video.text.trim(),
    };
    setState(() {
      uploading = true;
      error = null;
    });
    try {
      final movement = await api.request(
        'POST',
        '/v1/exercises',
        body: body,
        key: item.libraryRetry.key(body),
      );
      if (!mounted) return;
      if (items.contains(item)) {
        item.exerciseId ??= movement['id'] as String;
      }
      await loadLibrary();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Hareket klinik kütüphanesine eklendi. Hastaya özel set ve notlar şablona alınmadı.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => uploading = false);
    }
  }

  Future<void> saveTemplate() async {
    if (days.isEmpty ||
        items.isEmpty ||
        items.any((item) => item.exerciseId == null)) {
      setState(
        () => error =
            'Şablon için en az bir gün seçin. Hareketleri kütüphaneden ekleyin veya önce kütüphaneye kaydedin.',
      );
      return;
    }
    if (items.any(
      (item) =>
          positive(item.sets.text, 100) != null ||
          positive(item.repetitions.text, 1000) != null ||
          positive(item.duration.text, 86400) != null,
    )) {
      setState(() => error = 'Set, tekrar ve süre alanlarını kontrol edin.');
      return;
    }
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const ExerciseTemplateNameDialog(),
    );
    if (name == null || !mounted) return;
    final body = <String, dynamic>{
      'title': name,
      'weekdays': days.toList()..sort(),
      'items': [
        for (final item in items)
          {
            'exercise_id': item.exerciseId,
            'sets': int.tryParse(item.sets.text),
            'repetitions': int.tryParse(item.repetitions.text),
            'duration_seconds': int.tryParse(item.duration.text),
          },
      ],
    };
    setState(() {
      uploading = true;
      error = null;
    });
    try {
      await context.read<Workspace>().api.request(
        'POST',
        templatePath,
        body: body,
        key: templateRetry.key(body),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Egzersiz şablonu kaydedildi.')),
        );
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => uploading = false);
    }
  }

  Future<void> useTemplate() async {
    final id = await showDialog<String>(
      context: context,
      builder: (_) => ExerciseTemplatePicker(path: templatePath),
    );
    if (id == null || !mounted) return;
    if (title.text.trim().isNotEmpty ||
        items.any((item) => !item.isBlank) ||
        days.length != 7) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Şablonu taslağa yükle'),
          content: const Text(
            'Taslağın adı, hareketleri ve uygulama günleri şablondan alınacak. Tarihler ve programın genel notu korunacak.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Yükle'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
    }
    setState(() {
      uploading = true;
      error = null;
    });
    try {
      final result = await context.read<Workspace>().api.request(
        'GET',
        '$templatePath/$id',
      );
      if (!mounted) return;
      setState(() {
        for (final item in items) {
          item.dispose();
        }
        items
          ..clear()
          ..addAll(records(result['items']).map(DraftItem.fromProgram));
        title.text = result['title'] as String;
        days = (result['weekdays'] as List).cast<int>().toSet();
      });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => uploading = false);
    }
  }

  Future<void> save() async {
    if (uploading || !form.currentState!.validate()) return;
    if (items.isEmpty || days.isEmpty || end.isBefore(start)) {
      setState(
        () => error =
            'En az bir görev ve bir gün seçin. Tarih aralığını kontrol edin.',
      );
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    final state = context.read<Workspace>();
    final body = <String, dynamic>{
      'title': title.text.trim(),
      'kind': kind,
      'starts_on': dateOnly(start),
      'ends_on': dateOnly(end),
      'weekdays': days.toList()..sort(),
      'items': items.map((item) => item.serialize()).toList(),
      'note': note.text.trim(),
      'expected_revision': widget.program?.revision ?? 0,
    };
    final program = widget.program;
    final ok = await state.write(
      program == null ? 'POST' : 'PUT',
      program == null
          ? '/v1/relationships/${widget.care.id}/programs'
          : '/v1/programs/${program.id}',
      body,
      key: retry.key(body),
    );
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() {
        saving = false;
        error = state.error;
      });
    }
  }

  String? positive(String? value, int max) =>
      value == null || value.trim().isEmpty
      ? null
      : int.tryParse(value) == null ||
            int.parse(value) <= 0 ||
            int.parse(value) > max
      ? '1–$max arası'
      : null;

  @override
  Widget build(BuildContext context) => EditorFrame(
    title: widget.program == null ? 'Egzersiz Atama' : 'Programın yeni sürümü',
    sidePanel: kind == 'exercise' && library.isNotEmpty
        ? inlineLibrary()
        : null,
    onSave: save,
    saving: saving || uploading,
    error: error,
    child: DragTarget<Json>(
      onAcceptWithDetails: (d) => addLibraryItem(d.data),
      builder: (context, candidates, rejected) => Form(
        key: form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${widget.care.patient} · ${widget.care.clinic}',
              style: const TextStyle(color: muted),
            ),
            if (widget.care.specialty == 'physiotherapy' && kind == 'exercise')
              Wrap(
                spacing: 8,
                children: [
                  if (widget.program == null)
                    TextButton.icon(
                      onPressed: saving || uploading ? null : useTemplate,
                      icon: const Icon(Icons.library_books_outlined),
                      label: const Text('Şablondan başla'),
                    ),
                  TextButton.icon(
                    onPressed: saving || uploading ? null : saveTemplate,
                    icon: const Icon(Icons.bookmark_add_outlined),
                    label: const Text('Şablon olarak kaydet'),
                  ),
                ],
              ),
            const SizedBox(height: 20),
            TextFormField(
              controller: title,
              maxLength: 150,
              decoration: const InputDecoration(labelText: 'Program adı'),
              validator: (value) => (value?.trim().length ?? 0) < 2
                  ? 'Program adını girin.'
                  : null,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: kind,
              decoration: const InputDecoration(labelText: 'Program türü'),
              items: const [
                DropdownMenuItem(value: 'exercise', child: Text('Egzersiz')),
                DropdownMenuItem(value: 'nutrition', child: Text('Beslenme')),
              ],
              onChanged: (value) => setState(() => kind = value!),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                OutlinedButton.icon(
                  onPressed: () => chooseDate(true),
                  icon: const Icon(Icons.calendar_today_outlined, size: 17),
                  label: Text('Başlangıç ${dayLabel(dateOnly(start))}'),
                ),
                OutlinedButton.icon(
                  onPressed: () => chooseDate(false),
                  icon: const Icon(Icons.event_outlined, size: 17),
                  label: Text('Bitiş ${dayLabel(dateOnly(end))}'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              'Uygulama günleri',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: [
                for (int i = 1; i <= 7; i++)
                  FilterChip(
                    label: Text(
                      ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'][i - 1],
                    ),
                    selected: days.contains(i),
                    onSelected: (selected) =>
                        setState(() => selected ? days.add(i) : days.remove(i)),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            if (library.isNotEmpty && kind == 'exercise') ...[
              OutlinedButton.icon(
                key: const ValueKey('open-exercise-library'),
                onPressed: uploading || items.length >= 40
                    ? null
                    : chooseExercises,
                icon: const Icon(Icons.grid_view, size: 18),
                label: const Text('Hareket kütüphanesi'),
              ),
              const SizedBox(height: 20),
            ],
            for (final (index, item) in items.indexed) ...[
              Panel(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${index + 1}. ${kind == 'nutrition' ? 'Öğün / görev' : 'Hareket'}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Görevi çıkar',
                          onPressed: () => setState(() {
                            items.remove(item);
                            item.dispose();
                          }),
                          icon: const Icon(Icons.delete_outline, size: 20),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: item.name,
                      decoration: const InputDecoration(labelText: 'Adı'),
                      maxLength: 150,
                      validator: (value) => (value?.trim().length ?? 0) < 2
                          ? 'Görev adını girin.'
                          : null,
                    ),
                    if (item.diagramKey != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12, bottom: 12),
                        child: SizedBox(
                          width: 330,
                          child: ExerciseDiagram(
                            movement: item.diagramKey!,
                            height: 145,
                          ),
                        ),
                      ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: item.description,
                      maxLines: 3,
                      maxLength: 4000,
                      decoration: const InputDecoration(
                        labelText: 'Uygulama açıklaması',
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (kind == 'exercise') ...[
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          SizedBox(
                            width: 120,
                            child: TextFormField(
                              controller: item.sets,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Set',
                              ),
                              validator: (v) => positive(v, 100),
                            ),
                          ),
                          SizedBox(
                            width: 120,
                            child: TextFormField(
                              controller: item.repetitions,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Tekrar',
                              ),
                              validator: (v) => positive(v, 1000),
                            ),
                          ),
                          SizedBox(
                            width: 145,
                            child: TextFormField(
                              controller: item.duration,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Süre / saniye',
                              ),
                              validator: (v) => positive(v, 86400),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                    ],
                    TextFormField(
                      controller: item.note,
                      maxLength: 2000,
                      decoration: InputDecoration(
                        labelText: kind == 'nutrition'
                            ? 'Miktar, saat ve özel not'
                            : 'Hastaya özel not',
                      ),
                    ),
                    if (kind == 'exercise') ...[
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: item.video,
                        decoration: const InputDecoration(
                          labelText: 'YouTube video bağlantısı / isteğe bağlı',
                        ),
                        validator: (value) =>
                            (value?.isEmpty ?? true) ||
                                youtubeVideoUrl(value!) != null
                            ? null
                            : 'Video kimliği içeren bir HTTPS YouTube bağlantısı girin.',
                      ),
                      if (item.video.text.isNotEmpty)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: WebLink(
                            item.video.text,
                            'YouTube videosu',
                            video: true,
                          ),
                        ),
                    ],
                    const SizedBox(height: 14),
                    if (mediaLibrary.isNotEmpty)
                      DropdownButtonFormField<String>(
                        key: ValueKey(
                          '${identityHashCode(item)}-${item.mediaId}',
                        ),
                        initialValue: item.mediaId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Görsel veya video / isteğe bağlı',
                        ),
                        items: mediaLibrary
                            .map(
                              (media) => DropdownMenuItem<String>(
                                value: media['id'],
                                child: Text(
                                  media['filename'],
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (value) =>
                            setState(() => item.mediaId = value),
                      ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        TextButton.icon(
                          onPressed: uploading ? null : () => addMedia(item),
                          icon: const Icon(Icons.upload_outlined, size: 17),
                          label: Text(
                            uploading
                                ? 'Yükleniyor…'
                                : 'Kendi görselimi / videomu ekle',
                          ),
                        ),
                        if (item.mediaId != null)
                          TextButton(
                            onPressed: () => openEditor(
                              context,
                              MediaViewer(mediaId: item.mediaId!),
                            ),
                            child: const Text('Önizle'),
                          ),
                        if (item.mediaId != null)
                          TextButton(
                            onPressed: () =>
                                setState(() => item.mediaId = null),
                            child: const Text('Bağlantıyı çıkar'),
                          ),
                        if (kind == 'exercise')
                          TextButton.icon(
                            onPressed: uploading
                                ? null
                                : () => saveLibrary(item),
                            icon: const Icon(
                              Icons.library_add_outlined,
                              size: 17,
                            ),
                            label: const Text('Klinik kütüphanesine kaydet'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
            OutlinedButton.icon(
              onPressed: items.length >= 40
                  ? null
                  : () => setState(() => items.add(DraftItem())),
              icon: const Icon(Icons.add),
              label: const Text('Kendi içeriğimi ekle'),
            ),
            const SizedBox(height: 24),
            TextFormField(
              controller: note,
              maxLines: 3,
              maxLength: 4000,
              decoration: const InputDecoration(
                labelText: 'Programın genel notu',
              ),
            ),
            if (widget.program != null)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text(
                  'Yeni sürüm kaydedilir. Önceki sürüme bağlı tamamlanma kayıtları korunur.',
                  style: TextStyle(color: muted),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class FeedbackEditor extends StatefulWidget {
  const FeedbackEditor({
    super.key,
    required this.program,
    required this.item,
    required this.date,
    this.previous,
  });
  final Program program;
  final Json item;
  final DateTime date;
  final Json? previous;
  @override
  State<FeedbackEditor> createState() => _FeedbackEditorState();
}

class _FeedbackEditorState extends State<FeedbackEditor> {
  final retry = RetryIdentity();
  final note = TextEditingController();
  final bodyArea = TextEditingController();
  String result = 'completed';
  int? pain;
  bool saving = false;
  String? error;
  @override
  void initState() {
    super.initState();
    final p = widget.previous;
    if (p != null) {
      result = p['state'];
      pain = p['pain'];
      note.text = p['note'] ?? '';
      bodyArea.text = p['body_area'] ?? '';
    }
  }

  @override
  void dispose() {
    note.dispose();
    bodyArea.dispose();
    super.dispose();
  }

  Future<void> save() async {
    setState(() {
      saving = true;
      error = null;
    });
    final state = context.read<Workspace>();
    final body = <String, dynamic>{
      'scheduled_on': dateOnly(widget.date),
      'item_id': widget.item['id'],
      'program_revision':
          widget.previous?['program_revision'] ?? widget.program.revision,
      'expected_revision': widget.previous?['revision'] ?? 0,
      'state': result,
      'pain': pain,
      'body_area': bodyArea.text.trim(),
      'note': note.text.trim(),
    };
    final ok = await state.write(
      'POST',
      '/v1/programs/${widget.program.id}/completions',
      body,
      key: retry.key(body),
    );
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() {
        saving = false;
        error = state.error;
      });
    }
  }

  @override
  Widget build(BuildContext context) => EditorFrame(
    title: 'Uygulama geri bildirimi',
    onSave: save,
    saving: saving,
    error: error,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.item['name'],
          style: Theme.of(context).textTheme.titleLarge,
        ),
        Text(
          dayLabel(dateOnly(widget.date)),
          style: const TextStyle(color: muted),
        ),
        const SizedBox(height: 24),
        DropdownButtonFormField<String>(
          initialValue: result,
          decoration: const InputDecoration(labelText: 'Nasıl geçti?'),
          items: const [
            DropdownMenuItem(value: 'completed', child: Text('Tamamladım')),
            DropdownMenuItem(value: 'partial', child: Text('Kısmen yaptım')),
            DropdownMenuItem(value: 'unable', child: Text('Yapamadım')),
          ],
          onChanged: (value) => setState(() => result = value!),
        ),
        const SizedBox(height: 24),
        if (widget.program.data['kind'] == 'exercise' ||
            widget.previous?['pain'] != null) ...[
          const Text(
            'Ağrı şiddeti',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          const Text(
            'İsterseniz belirtin. 0 ağrı olmadığını, 10 en şiddetli ağrıyı ifade eder.',
            style: TextStyle(color: muted),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              ChoiceChip(
                label: const Text('Belirtmedim'),
                selected: pain == null,
                onSelected: (_) => setState(() => pain = null),
              ),
              for (int i = 0; i <= 10; i++)
                ChoiceChip(
                  label: Text('$i'),
                  selected: pain == i,
                  onSelected: (_) => setState(() => pain = i),
                ),
            ],
          ),
          const SizedBox(height: 22),
          TextField(
            controller: bodyArea,
            maxLength: 80,
            decoration: const InputDecoration(
              labelText: 'Ağrı bölgesi / isteğe bağlı',
            ),
          ),
        ],
        const SizedBox(height: 12),
        TextField(
          controller: note,
          maxLines: 4,
          maxLength: 4000,
          decoration: const InputDecoration(
            labelText: 'Uzmanınıza not / isteğe bağlı',
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Bu alan acil yardım kanalı değildir. Acil bir durumda uygulama yanıtını beklemeyin.',
          style: TextStyle(color: muted, fontSize: 12),
        ),
      ],
    ),
  );
}
