import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

String? youtubeVideoUrl(String value) {
  final uri = Uri.tryParse(value);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.userInfo.isNotEmpty ||
      uri.hasPort ||
      ![
        'youtube.com',
        'www.youtube.com',
        'm.youtube.com',
        'youtu.be',
      ].contains(uri.host)) {
    return null;
  }
  final id = uri.host == 'youtu.be'
      ? uri.pathSegments.firstOrNull
      : uri.path == '/watch'
      ? uri.queryParameters['v']
      : uri.pathSegments.length == 2 &&
            ['embed', 'shorts'].contains(uri.pathSegments.first)
      ? uri.pathSegments.last
      : null;
  return id != null && RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(id)
      ? 'https://www.youtube.com/watch?v=$id'
      : null;
}

class WebLink extends StatelessWidget {
  const WebLink(this.url, this.label, {super.key, this.video = false});
  final String url, label;
  final bool video;
  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: () async {
      final uri = Uri.tryParse(url);
      try {
        if (uri == null ||
            uri.scheme != 'https' ||
            uri.host.isEmpty ||
            uri.userInfo.isNotEmpty ||
            !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
          throw Exception('Bağlantı açılamadı.');
        }
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Bağlantı açılamadı.')));
        }
      }
    },
    icon: Icon(video ? Icons.play_circle_outline : Icons.open_in_new, size: 16),
    label: Text(label),
  );
}
