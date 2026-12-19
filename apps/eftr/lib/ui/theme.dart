import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

const ink = Color(0xff172e36);
const muted = Color(0xff495e66);
const accent = Color(0xff006f60);
const canvas = Color(0xfff2f5f4);
const line = Color(0xffcdd9d7);
const sidebar = Color(0xffffffff);
const accentSurface = Color(0xffe1f1ed);
const workspaceNavy = Color(0xff193b45);
const workspacePaper = Color(0xfff6f6f2);

ThemeData appTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: accent,
    primary: accent,
    onPrimary: Colors.white,
    surface: Colors.white,
    onSurface: ink,
    outline: line,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: canvas,
    fontFamily: 'Inter',
    splashFactory: InkRipple.splashFactory,
    textTheme: const TextTheme(
      headlineLarge: TextStyle(
        fontSize: 30,
        fontWeight: FontWeight.w700,
        letterSpacing: -.8,
        color: ink,
      ),
      headlineMedium: TextStyle(
        fontSize: 26,
        fontWeight: FontWeight.w600,
        letterSpacing: -.7,
        color: ink,
      ),
      titleLarge: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        color: ink,
      ),
      titleMedium: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: ink,
      ),
      bodyLarge: TextStyle(fontSize: 15, color: ink, height: 1.45),
      bodyMedium: TextStyle(fontSize: 14, color: ink, height: 1.5),
      bodySmall: TextStyle(fontSize: 13, color: muted, height: 1.5),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: ink,
      elevation: 0,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: accent, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        textStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: ink,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        side: const BorderSide(color: line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        textStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: ink,
        borderRadius: BorderRadius.circular(5),
      ),
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: accentSurface,
      height: 64,
    ),
    dividerTheme: const DividerThemeData(color: line, thickness: 1),
    chipTheme: ChipThemeData(
      side: const BorderSide(color: line),
      selectedColor: accentSurface,
      backgroundColor: canvas,
      showCheckmark: false,
      labelStyle: const TextStyle(
        fontFamily: 'Inter',
        fontSize: 12,
        color: ink,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
    ),
  );
}

String dayLabel(String value) =>
    DateFormat('d MMM yyyy', 'tr').format(DateTime.parse(value).toLocal());
String dateOnly(DateTime date) => DateFormat('yyyy-MM-dd').format(date);
String numberLabel(num? value) =>
    value == null ? 'Ölçülmedi' : NumberFormat('0.##', 'tr').format(value);

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: line),
      borderRadius: BorderRadius.circular(10),
    ),
    child: child,
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.subtitle, this.action});
  final String title;
  final String? subtitle;
  final Widget? action;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, size) {
      final heading = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(subtitle!, style: const TextStyle(color: muted)),
          ],
        ],
      );
      if (size.maxWidth < 460 ||
          MediaQuery.textScalerOf(context).scale(14) > 20) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            heading,
            if (action != null) ...[const SizedBox(height: 12), action!],
          ],
        );
      }
      return Row(
        children: [
          Expanded(child: heading),
          if (action != null) ...[const SizedBox(width: 16), action!],
        ],
      );
    },
  );
}

class Avatar extends StatelessWidget {
  const Avatar(this.name, {super.key, this.size = 46});
  final String name;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: accentSurface,
      borderRadius: BorderRadius.circular(size * .25),
    ),
    alignment: Alignment.center,
    child: Text(
      name.isEmpty
          ? 'E'
          : name
                .split(' ')
                .where((e) => e.isNotEmpty)
                .take(2)
                .map((e) => e[0])
                .join()
                .toUpperCase(),
      style: TextStyle(
        color: accent,
        fontSize: size * .32,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState(
    this.title,
    this.description, {
    super.key,
    this.icon = Icons.inbox_outlined,
  });
  final String title, description;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 16),
    child: Column(
      children: [
        Icon(icon, size: 32, color: muted),
        const SizedBox(height: 14),
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (description.isNotEmpty) const SizedBox(height: 8),
        if (description.isNotEmpty)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Text(
              description,
              textAlign: TextAlign.center,
              style: const TextStyle(color: muted),
            ),
          ),
      ],
    ),
  );
}

class Brand extends StatelessWidget {
  const Brand({super.key, this.light = false, this.size = 22});
  final bool light;
  final double size;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: size + 9,
        height: size + 9,
        decoration: BoxDecoration(
          color: light ? Colors.white : accent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(
          Icons.accessibility_new_rounded,
          size: size,
          color: light ? workspaceNavy : Colors.white,
        ),
      ),
      const SizedBox(width: 10),
      Text(
        'E-FTR',
        style: TextStyle(
          color: light ? Colors.white : accent,
          fontSize: size,
          fontWeight: FontWeight.w600,
          letterSpacing: -.8,
        ),
      ),
    ],
  );
}

class StatusTag extends StatelessWidget {
  const StatusTag(this.label, {super.key, this.color = muted});
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .08),
      borderRadius: BorderRadius.circular(4),
    ),
    child: Text(
      label,
      style: TextStyle(
        fontSize: 12,
        color: color.computeLuminance() > .18 ? ink : color,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}
