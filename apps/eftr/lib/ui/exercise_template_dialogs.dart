import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../domain/models.dart';
import '../state/workspace.dart';

class ExerciseTemplateNameDialog extends StatefulWidget {
  const ExerciseTemplateNameDialog({super.key});

  @override
  State<ExerciseTemplateNameDialog> createState() =>
      _ExerciseTemplateNameDialogState();
}

class _ExerciseTemplateNameDialogState
    extends State<ExerciseTemplateNameDialog> {
  final _form = GlobalKey<FormState>();
  String _name = '';

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Egzersiz şablonu kaydet'),
    scrollable: true,
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            autofocus: true,
            maxLength: 150,
            decoration: const InputDecoration(labelText: 'Şablon adı'),
            validator: (value) => (value?.trim().length ?? 0) < 2
                ? 'En az iki karakterlik bir ad girin.'
                : null,
            onSaved: (value) => _name = value!.trim(),
          ),
          const Text(
            'Klinik ekibi bu şablonu kullanabilir. Hasta adı içermeyen genel bir ad yazın. Yalnızca kütüphane hareketleri, uygulama günleri, set, tekrar ve süre kaydedilir.',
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
        onPressed: () {
          if (!_form.currentState!.validate()) return;
          _form.currentState!.save();
          Navigator.pop(context, _name);
        },
        child: const Text('Şablonu kaydet'),
      ),
    ],
  );
}

class ExerciseTemplatePicker extends StatefulWidget {
  const ExerciseTemplatePicker({super.key, required this.path});

  final String path;

  @override
  State<ExerciseTemplatePicker> createState() => _ExerciseTemplatePickerState();
}

class _ExerciseTemplatePickerState extends State<ExerciseTemplatePicker> {
  final _search = TextEditingController();
  List<Json> _templates = [];
  final _previousOffsets = <int>[];
  int _offset = 0;
  int? _nextOffset;
  String _query = '';
  bool _busy = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(0);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<bool> _load(int offset) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final query = Uri(queryParameters: {'q': _query, 'offset': '$offset'});
      final result = await context.read<Workspace>().api.request(
        'GET',
        '${widget.path}$query',
      );
      if (!mounted) return false;
      setState(() {
        _offset = offset;
        _templates = records(result['items']);
        _nextOffset = result['next_offset'] as int?;
      });
      return true;
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _searchTemplates() async {
    if (_busy) return;
    final oldQuery = _query;
    _query = _search.text.trim();
    if (await _load(0)) {
      if (mounted) setState(_previousOffsets.clear);
    } else {
      _query = oldQuery;
    }
  }

  Future<void> _delete(Json item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Şablonu sil'),
        content: Text(
          '“${item['title']}” klinik kütüphanesinden silinecek. Hastalara atanmış programlar korunur.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<Workspace>().api.request(
        'DELETE',
        '${widget.path}/${item['id']}',
      );
      if (mounted) {
        setState(() => _templates.remove(item));
        await _load(_offset);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Egzersiz şablonları'),
    scrollable: true,
    content: SizedBox(
      width: 480,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _search,
            enabled: !_busy,
            maxLength: 150,
            onSubmitted: (_) => _searchTemplates(),
            decoration: InputDecoration(
              labelText: 'Şablon adı',
              suffixIcon: IconButton(
                tooltip: 'Şablon ara',
                onPressed: _busy ? null : _searchTemplates,
                icon: const Icon(Icons.search),
              ),
            ),
          ),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (!_busy && _error == null && _templates.isEmpty)
            const Text('Bu sayfada şablon yok.'),
          for (final item in _templates)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(item['title'] as String),
              subtitle: Text('${item['item_count']} hareket'),
              onTap: _busy ? null : () => Navigator.pop(context, item['id']),
              trailing: item['can_delete'] == true
                  ? IconButton(
                      tooltip: 'Şablonu sil',
                      onPressed: _busy ? null : () => _delete(item),
                      icon: const Icon(Icons.delete_outline),
                    )
                  : null,
            ),
          Wrap(
            children: [
              if (_previousOffsets.isNotEmpty)
                TextButton(
                  onPressed: _busy
                      ? null
                      : () async {
                          if (await _load(_previousOffsets.last) && mounted) {
                            setState(_previousOffsets.removeLast);
                          }
                        },
                  child: const Text('Önceki'),
                ),
              if (_nextOffset case final next?)
                TextButton(
                  onPressed: _busy
                      ? null
                      : () async {
                          final previous = _offset;
                          if (await _load(next) && mounted) {
                            setState(() => _previousOffsets.add(previous));
                          }
                        },
                  child: const Text('Sonraki'),
                ),
            ],
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Kapat'),
      ),
    ],
  );
}
