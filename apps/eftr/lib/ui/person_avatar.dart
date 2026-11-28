import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/workspace.dart';
import 'theme.dart';

class PersonAvatar extends StatefulWidget {
  const PersonAvatar({
    super.key,
    required this.name,
    required this.userId,
    this.photoVersion,
    this.symbol,
    this.size = 46,
  });
  final String name, userId;
  final String? photoVersion, symbol;
  final double size;
  @override
  State<PersonAvatar> createState() => _PersonAvatarState();
}

class _PersonAvatarState extends State<PersonAvatar> {
  Future<Uint8List>? photo;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(covariant PersonAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userId != widget.userId ||
        oldWidget.photoVersion != widget.photoVersion) {
      load();
    }
  }

  void load() {
    photo = widget.photoVersion == null
        ? null
        : context.read<Workspace>().api.download(
            widget.userId,
            profilePhoto: true,
          );
  }

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        color: const Color(0xffe1eee6),
        borderRadius: BorderRadius.circular(widget.size * .32),
      ),
      child: widget.symbol == null
          ? Avatar(widget.name, size: widget.size)
          : Icon(
              {
                    'leaf': Icons.eco_outlined,
                    'sun': Icons.wb_sunny_outlined,
                    'wave': Icons.waves,
                    'mountain': Icons.landscape_outlined,
                  }[widget.symbol] ??
                  Icons.eco_outlined,
              color: teal,
              size: widget.size * .48,
            ),
    );
    if (photo == null) return fallback;
    return FutureBuilder<Uint8List>(
      key: ValueKey('${widget.userId}-${widget.photoVersion}'),
      future: photo,
      builder: (context, snapshot) => snapshot.hasData
          ? ClipRRect(
              borderRadius: BorderRadius.circular(widget.size * .32),
              child: Image.memory(
                snapshot.data!,
                width: widget.size,
                height: widget.size,
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                errorBuilder: (_, error, trace) => fallback,
              ),
            )
          : fallback,
    );
  }
}
