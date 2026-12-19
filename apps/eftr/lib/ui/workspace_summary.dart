import 'package:flutter/material.dart';
import '../domain/models.dart';
import '../domain/worklist.dart';
import 'theme.dart';

class PatientHomeScreen extends StatefulWidget {
  const PatientHomeScreen({
    super.key,
    required this.relationships,
    required this.onJoin,
    required this.onRefresh,
    required this.onOpen,
  });

  final List<Care> relationships;
  final VoidCallback onJoin;
  final Future<void> Function() onRefresh;
  final void Function(Care, int) onOpen;

  @override
  State<PatientHomeScreen> createState() => _PatientHomeScreenState();
}

class _PatientHomeScreenState extends State<PatientHomeScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final approved = findWorklistPatients(
      widget.relationships.where((care) => care.approved),
      query: _search.text,
      filter: WorklistFilter.all,
      sort: WorklistSort.name,
    );
    approved.sort((a, b) {
      final unread = b.unread.compareTo(a.unread);
      return unread == 0
          ? worklistSearchText(a.clinic).compareTo(worklistSearchText(b.clinic))
          : unread;
    });
    final pending = widget.relationships.where(
      (care) => care.status == 'pending',
    );
    final rejected = widget.relationships.where(
      (care) => care.status == 'rejected',
    );
    final closed = widget.relationships.where((care) => care.closed);
    final hasActive = widget.relationships.any((care) => care.approved);
    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        children: [
          SectionTitle(
            'Bugün',
            subtitle: dayLabel(DateTime.now().toIso8601String()),
            action: FilledButton.icon(
              onPressed: widget.onJoin,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Kod ile katıl'),
            ),
          ),
          if (pending.isNotEmpty || rejected.isNotEmpty) ...[
            const SizedBox(height: 24),
            const SectionTitle('Katılım isteklerim'),
            const SizedBox(height: 10),
            for (final care in pending)
              _membership(
                care,
                'Onay bekliyor',
                Icons.hourglass_top,
                const Color(0xff96601b),
              ),
            for (final care in rejected)
              _membership(
                care,
                'Reddedildi',
                Icons.info_outline,
                const Color(0xffa33a32),
              ),
            if (pending.isNotEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'Uzmanınız onayladığında takip alanınız açılır.',
                  style: TextStyle(color: muted),
                ),
              ),
            if (rejected.isNotEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'Reddedilen istek için kliniğinizle iletişime geçebilirsiniz.',
                  style: TextStyle(color: muted),
                ),
              ),
          ],
          const SizedBox(height: 24),
          if (hasActive) ...[
            const SectionTitle('Aktif takiplerim'),
            const SizedBox(height: 12),
            if (_search.text.isNotEmpty ||
                widget.relationships.where((care) => care.approved).length >
                    3) ...[
              TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Uzman veya klinik ara',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Aramayı temizle',
                          onPressed: () => setState(_search.clear),
                          icon: const Icon(Icons.clear),
                        ),
                ),
              ),
              const SizedBox(height: 14),
            ],
            if (approved.isEmpty)
              const EmptyState('Takip bulunamadı', 'Aramayı değiştirin.'),
            LayoutBuilder(
              builder: (context, space) => Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  for (final care in approved)
                    SizedBox(
                      width: space.maxWidth >= 760
                          ? (space.maxWidth - 16) / 2
                          : space.maxWidth,
                      child: PatientClinicCard(
                        care: care,
                        onOpen: () => widget.onOpen(care, 0),
                        onProgram: () => widget.onOpen(
                          care,
                          care.specialty == 'nutrition' ? 7 : 2,
                        ),
                        onMessages: () => widget.onOpen(care, 4),
                        onProgress: () => widget.onOpen(care, 3),
                        onFiles: () => widget.onOpen(care, 8),
                      ),
                    ),
                ],
              ),
            ),
          ] else if (pending.isEmpty && rejected.isEmpty)
            const Panel(
              child: EmptyState(
                'Kliniğinize katılın',
                'Uzmanınızın paylaştığı katılım kodunu kullanarak takip isteği gönderin.',
                icon: Icons.person_add_alt_1_outlined,
              ),
            ),
          if (closed.isNotEmpty) ...[
            const SizedBox(height: 18),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: EdgeInsets.zero,
              title: Text('Kapalı takipler (${closed.length})'),
              children: [
                for (final care in closed)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.archive_outlined),
                    title: Text(care.clinic),
                    subtitle: Text(care.expert),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => widget.onOpen(care, 0),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _membership(Care care, String label, IconData icon, Color color) =>
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon, color: color),
        title: Text(care.clinic),
        subtitle: Text(care.expert),
        trailing: StatusTag(label, color: color),
      );
}

class PatientClinicCard extends StatelessWidget {
  const PatientClinicCard({
    super.key,
    required this.care,
    required this.onOpen,
    required this.onProgram,
    required this.onMessages,
    this.onProgress,
    this.onFiles,
  });
  final Care care;
  final VoidCallback onOpen, onProgram, onMessages;
  final VoidCallback? onProgress, onFiles;
  @override
  Widget build(BuildContext context) => Panel(
    padding: const EdgeInsets.all(22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onOpen,
            borderRadius: BorderRadius.circular(8),
            child: Row(
              children: [
                Avatar(care.expert, size: 46),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        care.clinic,
                        style: const TextStyle(
                          color: accent,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        care.expert,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right,
                  color: muted,
                  size: 20,
                  semanticLabel: 'Takibi aç',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 22),
        Text(
          care.specialty == 'nutrition'
              ? 'Beslenme takibi'
              : (care.data['current_exercise_count'] ?? 0) == 0
              ? 'Güncel egzersiz programı bekleniyor'
              : '${care.data['current_exercise_count']} güncel egzersiz programı',
          style: const TextStyle(color: muted),
        ),
        if ((care.data['diagnosis'] as String? ?? '').isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(care.data['diagnosis']),
        ],
        const SizedBox(height: 22),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            FilledButton.icon(
              onPressed: onProgram,
              icon: Icon(
                care.specialty == 'nutrition'
                    ? Icons.restaurant_outlined
                    : Icons.fitness_center,
                size: 18,
              ),
              label: Text(
                care.specialty == 'nutrition'
                    ? 'Öğünlerimi Aç'
                    : 'Programımı Aç',
              ),
            ),
            OutlinedButton.icon(
              onPressed: onMessages,
              icon: const Icon(Icons.chat_bubble_outline, size: 18),
              label: Text(
                care.unread > 0 ? 'Mesajlar (${care.unread})' : 'Mesajlar',
              ),
            ),
            if (onProgress != null)
              TextButton.icon(
                onPressed: onProgress,
                icon: const Icon(Icons.insights_outlined, size: 18),
                label: const Text('Gelişim'),
              ),
            if (onFiles != null)
              TextButton.icon(
                onPressed: onFiles,
                icon: const Icon(Icons.folder_outlined, size: 18),
                label: const Text('Dosyalar'),
              ),
          ],
        ),
      ],
    ),
  );
}
