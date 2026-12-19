import 'package:flutter/material.dart';
import '../domain/models.dart';
import 'theme.dart';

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
