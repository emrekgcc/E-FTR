import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';
import '../state/workspace.dart';
import 'theme.dart';

class MediaViewer extends StatefulWidget {
  const MediaViewer({super.key, required this.mediaId});
  final String mediaId;
  @override
  State<MediaViewer> createState() => _MediaViewerState();
}

class _MediaViewerState extends State<MediaViewer> {
  VideoPlayerController? controller;
  Uint8List? image;
  String title = 'Hareket içeriği';
  String? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final api = context.read<Workspace>().api;
    try {
      final info = await api.request(
        'GET',
        '/v1/library-media/${widget.mediaId}/info',
      );
      if (!mounted) return;
      title = info['filename'];
      if (info['mime_type'] == 'video/mp4') {
        final player = VideoPlayerController.networkUrl(
          api.libraryMediaUri(widget.mediaId),
          httpHeaders: api.mediaHeaders,
        );
        controller = player;
        await player.initialize().timeout(const Duration(seconds: 25));
      } else {
        image = await api.download(widget.mediaId, library: true);
      }
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'İçerik açılmadı. Bağlantıyı ve dosyanın oynatılabilirliğini kontrol edin. Videolar için MP4/H.264 kullanın.',
        );
      }
    }
  }

  @override
  void dispose() {
    controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 8, 12),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium,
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
      const Divider(height: 1),
      Expanded(
        child: error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(error!),
                ),
              )
            : image != null
            ? InteractiveViewer(
                child: Center(
                  child: Image.memory(
                    image!,
                    fit: BoxFit.contain,
                    errorBuilder: (_, error, trace) =>
                        const Text('Görsel okunamadı.'),
                  ),
                ),
              )
            : controller?.value.isInitialized == true
            ? ValueListenableBuilder<VideoPlayerValue>(
                valueListenable: controller!,
                builder: (context, value, child) => Column(
                  children: [
                    Expanded(
                      child: Container(
                        color: Colors.black,
                        alignment: Alignment.center,
                        child: AspectRatio(
                          aspectRatio: value.aspectRatio,
                          child: VideoPlayer(controller!),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: value.isPlaying ? 'Duraklat' : 'Oynat',
                            onPressed: () => value.isPlaying
                                ? controller!.pause()
                                : controller!.play(),
                            icon: Icon(
                              value.isPlaying
                                  ? Icons.pause_circle
                                  : Icons.play_circle,
                            ),
                          ),
                          Expanded(
                            child: Slider(
                              value: value.position.inMilliseconds
                                  .toDouble()
                                  .clamp(
                                    0,
                                    value.duration.inMilliseconds.toDouble(),
                                  ),
                              max: value.duration.inMilliseconds > 0
                                  ? value.duration.inMilliseconds.toDouble()
                                  : 1,
                              onChanged: (position) => controller!.seekTo(
                                Duration(milliseconds: position.round()),
                              ),
                            ),
                          ),
                          Text(
                            '${value.position.inMinutes}:${(value.position.inSeconds % 60).toString().padLeft(2, '0')}',
                            style: const TextStyle(color: muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              )
            : const Center(child: CircularProgressIndicator()),
      ),
    ],
  );
}
