import 'package:flutter/material.dart';
import '../domain/models.dart';
import 'exercise_diagram.dart';
import 'theme.dart';
import 'web_link.dart';

Future<List<Json>?> pickExercises(BuildContext context, List<Json> library) =>
    showDialog<List<Json>>(
      context: context,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.all(12),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1020, maxHeight: 800),
          child: ExercisePicker(library: library),
        ),
      ),
    );

class ExercisePicker extends StatefulWidget {
  const ExercisePicker({super.key, required this.library});
  final List<Json> library;
  @override
  State<ExercisePicker> createState() => _ExercisePickerState();
}

class _ExercisePickerState extends State<ExercisePicker> {
  final selected = <Json>[];
  String query = '', region = '';
  void add(Json item) {
    if (!selected.any((entry) => entry['id'] == item['id'])) {
      setState(() => selected.add(item));
    }
  }

  String normalized(String value) => value
      .toLowerCase()
      .replaceAll('ı', 'i')
      .replaceAll('ş', 's')
      .replaceAll('ğ', 'g')
      .replaceAll('ö', 'o')
      .replaceAll('ü', 'u')
      .replaceAll('ç', 'c');

  Future<void> details(Json item) => showDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(item['name']),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (item['diagram_key'] != null)
                ExerciseDiagram(movement: item['diagram_key'], height: 210),
              const SizedBox(height: 18),
              Text(item['description']),
              const SizedBox(height: 16),
              Text(
                item['source'] ?? 'Klinik içeriği',
                style: const TextStyle(color: muted, fontSize: 12),
              ),
              if (item['diagram_key'] != null)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    'Özgün şematik çizim. Uygulama tekniği kaynak videodan ve uzman tarafından değerlendirilir.',
                    style: TextStyle(color: muted, fontSize: 11),
                  ),
                ),
              if ((item['video_url'] as String? ?? '').isNotEmpty)
                WebLink(item['video_url'], 'YouTube videosu', video: true),
              if ((item['source_url'] as String? ?? '').isNotEmpty)
                WebLink(item['source_url'], 'Kaynak sayfa'),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Kapat'),
        ),
        FilledButton(
          onPressed: () {
            add(item);
            Navigator.pop(context);
          },
          child: const Text('Seç'),
        ),
      ],
    ),
  );

  Widget chosen(bool wide) => DragTarget<Json>(
    onAcceptWithDetails: (details) => add(details.data),
    builder: (context, candidates, rejected) => Container(
      color: candidates.isNotEmpty ? accentSurface : canvas,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Seçilen hareketler · ${selected.length}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          if (selected.isEmpty)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                wide
                    ? 'Hareketleri seçin veya buraya sürükleyin'
                    : 'Hareket seçin',
                style: const TextStyle(color: muted),
              ),
            ),
          Expanded(
            child: ReorderableListView.builder(
              buildDefaultDragHandles: false,
              itemCount: selected.length,
              onReorder: (oldIndex, newIndex) => setState(() {
                if (newIndex > oldIndex) newIndex--;
                selected.insert(newIndex, selected.removeAt(oldIndex));
              }),
              itemBuilder: (context, index) => ListTile(
                key: ValueKey(selected[index]['id']),
                leading: ReorderableDragStartListener(
                  index: index,
                  child: const Icon(Icons.drag_indicator, size: 18),
                ),
                title: Text(
                  selected[index]['name'],
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: IconButton(
                  tooltip: 'Seçimden çıkar',
                  onPressed: () => setState(() => selected.removeAt(index)),
                  icon: const Icon(Icons.close, size: 17),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final regions = widget.library
        .map((item) => item['body_region'] as String? ?? 'Klinik içeriği')
        .toSet()
        .toList();
    final filtered = widget.library
        .where(
          (item) =>
              (region.isEmpty || item['body_region'] == region) &&
              normalized(
                '${item['name']} ${item['body_region'] ?? ''}',
              ).contains(normalized(query)),
        )
        .toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 8, 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Hareket kütüphanesi',
                  style: Theme.of(context).textTheme.titleLarge,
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
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            decoration: const InputDecoration(
              hintText: 'Hareket veya bölge ara',
              prefixIcon: Icon(Icons.search, size: 18),
            ),
            onChanged: (value) => setState(() => query = value),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                for (final value in ['', ...regions])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(value.isEmpty ? 'Tümü' : value),
                      selected: region == value,
                      onSelected: (_) => setState(() => region = value),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, size) {
              final wide = size.maxWidth >= 700;
              final list = ListView.builder(
                itemCount: filtered.length,
                itemBuilder: (context, index) {
                  final item = filtered[index];
                  final added = selected.any(
                    (entry) => entry['id'] == item['id'],
                  );
                  final row = Container(
                    padding: const EdgeInsets.all(14),
                    decoration: const BoxDecoration(
                      border: Border(bottom: BorderSide(color: line)),
                    ),
                    child: Row(
                      children: [
                        if (item['diagram_key'] != null)
                          SizedBox(
                            width: wide ? 170 : 100,
                            child: ExerciseDiagram(
                              movement: item['diagram_key'],
                              height: wide ? 100 : 80,
                            ),
                          )
                        else
                          const SizedBox(
                            width: 60,
                            child: Icon(Icons.accessibility_new, color: muted),
                          ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item['name'],
                                style: const TextStyle(
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                item['body_region'] ?? 'Klinik içeriği',
                                style: const TextStyle(
                                  color: muted,
                                  fontSize: 11,
                                ),
                              ),
                              TextButton(
                                onPressed: () => details(item),
                                child: const Text('İncele / video'),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          key: ValueKey('select-${item['id']}'),
                          tooltip: added ? 'Seçildi' : 'Programa seç',
                          onPressed: added ? null : () => add(item),
                          icon: Icon(
                            added ? Icons.check : Icons.add_circle_outline,
                            size: 22,
                          ),
                        ),
                      ],
                    ),
                  );
                  return wide
                      ? Draggable<Json>(
                          data: item,
                          feedback: Material(
                            elevation: 4,
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(item['name']),
                            ),
                          ),
                          childWhenDragging: Opacity(opacity: .35, child: row),
                          child: row,
                        )
                      : row;
                },
              );
              return wide
                  ? Row(
                      children: [
                        Expanded(child: list),
                        const VerticalDivider(width: 1),
                        SizedBox(width: 260, child: chosen(true)),
                      ],
                    )
                  : list;
            },
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${selected.length} hareket',
                  style: const TextStyle(color: muted),
                ),
              ),
              FilledButton(
                key: const ValueKey('confirm-exercises'),
                onPressed: selected.isEmpty
                    ? null
                    : () => Navigator.pop(context, selected),
                child: const Text('Programa ekle'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
