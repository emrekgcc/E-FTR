import 'package:flutter/material.dart';
import '../domain/models.dart';
import 'theme.dart';

class WorkspaceSummary extends StatelessWidget {
  const WorkspaceSummary({
    super.key,
    required this.relationships,
    required this.expert,
    required this.onMessages,
    required this.onRequests,
  });
  final List<Care> relationships;
  final bool expert;
  final VoidCallback onMessages, onRequests;

  @override
  Widget build(BuildContext context) {
    final active = relationships.where((care) => care.approved).length;
    final pending = relationships
        .where((care) => care.status == 'pending')
        .length;
    final unread = relationships
        .where((care) => care.approved)
        .fold<int>(0, (sum, care) => sum + care.unread);
    final cards = [
      _SummaryCard(
        title: expert ? 'Aktif Hasta' : 'Bağlı Klinik',
        value: '$active',
        icon: Icons.people_outline,
      ),
      _SummaryCard(
        title: 'Katılım İsteği',
        value: '$pending',
        icon: Icons.person_add_alt,
        onTap: expert ? onRequests : null,
      ),
      _SummaryCard(
        title: 'Okunmamış Mesaj',
        value: '$unread',
        icon: Icons.chat_bubble_outline,
        onTap: onMessages,
        featured: true,
      ),
    ];
    return LayoutBuilder(
      builder: (context, size) {
        final columns = size.maxWidth >= 680
            ? 3
            : size.maxWidth >= 460
            ? 2
            : 1;
        return Wrap(
          spacing: 18,
          runSpacing: 14,
          children: cards
              .map(
                (card) => SizedBox(
                  width: (size.maxWidth - 18 * (columns - 1)) / columns,
                  child: card,
                ),
              )
              .toList(),
        );
      },
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.title,
    required this.value,
    required this.icon,
    this.onTap,
    this.featured = false,
  });
  final String title, value;
  final IconData icon;
  final VoidCallback? onTap;
  final bool featured;
  @override
  Widget build(BuildContext context) => Material(
    color: featured ? accent : Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: BorderSide(color: featured ? accent : line),
    ),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 13,
                      color: featured ? Colors.white : muted,
                    ),
                  ),
                ),
                Icon(icon, size: 23, color: featured ? Colors.white : accent),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              value,
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.w700,
                color: featured ? Colors.white : ink,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class PatientClinicCard extends StatelessWidget {
  const PatientClinicCard({
    super.key,
    required this.care,
    required this.onOpen,
    required this.onProgram,
    required this.onMessages,
  });
  final Care care;
  final VoidCallback onOpen, onProgram, onMessages;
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
              : 'Egzersiz ve muayene takibi',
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
          ],
        ),
      ],
    ),
  );
}
