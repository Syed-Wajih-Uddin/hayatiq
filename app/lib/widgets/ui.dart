import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Shared building blocks of the HayatIQ interface.

enum Tone { neutral, brand, info, positive, caution, critical }

extension ToneColors on Tone {
  Color get strong => switch (this) {
    Tone.neutral => AppColors.muted,
    Tone.brand => AppColors.primary,
    Tone.info => AppColors.info,
    Tone.positive => AppColors.positive,
    Tone.caution => AppColors.caution,
    Tone.critical => AppColors.critical,
  };
  Color get soft => switch (this) {
    Tone.neutral => AppColors.neutralSoft,
    Tone.brand => AppColors.primarySoft,
    Tone.info => AppColors.infoSoft,
    Tone.positive => AppColors.positiveSoft,
    Tone.caution => AppColors.cautionSoft,
    Tone.critical => AppColors.criticalSoft,
  };
  IconData get icon => switch (this) {
    Tone.positive => Icons.check_circle_outline,
    Tone.caution => Icons.warning_amber_rounded,
    Tone.critical => Icons.error_outline,
    _ => Icons.info_outline,
  };
}

/// The mark: an H whose crossbar is a heartbeat.
class BrandMark extends StatelessWidget {
  final double size;
  final bool inverted;
  const BrandMark({super.key, this.size = 48, this.inverted = false});

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'HayatIQ',
    image: true,
    child: CustomPaint(
      size: Size.square(size),
      painter: _MarkPainter(
        back: inverted ? Colors.white : AppColors.primary,
        front: inverted ? AppColors.primary : Colors.white,
      ),
    ),
  );
}

class _MarkPainter extends CustomPainter {
  final Color back;
  final Color front;
  const _MarkPainter({required this.back, required this.front});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(s * 0.26)),
      Paint()..color = back,
    );
    final pen = Paint()
      ..color = front
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.085
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawLine(Offset(s * .29, s * .25), Offset(s * .29, s * .75), pen);
    canvas.drawLine(Offset(s * .71, s * .25), Offset(s * .71, s * .75), pen);
    canvas.drawPath(
      Path()
        ..moveTo(s * .29, s * .52)
        ..lineTo(s * .40, s * .52)
        ..lineTo(s * .47, s * .37)
        ..lineTo(s * .54, s * .64)
        ..lineTo(s * .60, s * .52)
        ..lineTo(s * .71, s * .52),
      pen,
    );
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.back != back || old.front != front;
}

/// White surface with a hairline border. Give it [onTap] to make it a button.
class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color color;
  final Color borderColor;
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.color = AppColors.surface,
    this.borderColor = AppColors.line,
  });

  @override
  Widget build(BuildContext context) => Material(
    color: color,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: BorderSide(color: borderColor),
    ),
    child: InkWell(
      onTap: onTap,
      child: Padding(padding: padding, child: child),
    ),
  );
}

/// Related rows on one surface, separated by hairlines.
class RowGroup extends StatelessWidget {
  final List<Widget> children;
  const RowGroup({super.key, required this.children});

  @override
  Widget build(BuildContext context) => Panel(
    padding: EdgeInsets.zero,
    child: Column(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const Divider(height: 1, indent: 64),
          children[i],
        ],
      ],
    ),
  );
}

/// Icon in a softly tinted square.
class IconTile extends StatelessWidget {
  final IconData icon;
  final Tone tone;
  final double size;
  const IconTile(
    this.icon, {
    super.key,
    this.tone = Tone.brand,
    this.size = 40,
  });

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: tone.soft,
      borderRadius: BorderRadius.circular(size * 0.25),
    ),
    child: Icon(icon, size: size * 0.55, color: tone.strong),
  );
}

/// One destination in a [RowGroup].
class NavRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final Tone tone;
  const NavRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.trailing,
    this.tone = Tone.brand,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        child: Row(
          children: [
            IconTile(icon, tone: tone),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: text.titleMedium),
                  if (subtitle != null && subtitle!.isNotEmpty)
                    Text(subtitle!, style: text.bodySmall),
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            if (trailing == null && onTap != null)
              const Icon(Icons.chevron_right, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}

/// Message that needs attention but not a dialog.
class Notice extends StatelessWidget {
  final String text;
  final String? title;
  final Tone tone;
  final IconData? icon;
  final VoidCallback? onTap;
  const Notice(
    this.text, {
    super.key,
    this.title,
    this.tone = Tone.info,
    this.icon,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme;
    return Material(
      color: tone.soft,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon ?? tone.icon, size: 20, color: tone.strong),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (title != null)
                      Text(
                        title!,
                        style: style.titleSmall?.copyWith(
                          color: AppColors.ink,
                        ),
                      ),
                    Text(
                      text,
                      style: style.bodySmall?.copyWith(color: AppColors.ink),
                    ),
                  ],
                ),
              ),
              if (onTap != null)
                Icon(Icons.chevron_right, size: 20, color: tone.strong),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small status label. The words carry the meaning, the colour supports it.
class StatusTag extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;
  const StatusTag(
    this.label, {
    super.key,
    this.color = AppColors.muted,
    this.icon,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: Color.alphaBlend(color.withAlpha(26), Colors.white),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
        ],
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12.5,
              height: 1.25,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Screen or section with nothing in it yet, and what to do about it.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconTile(icon, size: 56),
              const SizedBox(height: 16),
              Text(title, style: text.titleLarge, textAlign: TextAlign.center),
              if (message != null) ...[
                const SizedBox(height: 6),
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: text.bodyMedium?.copyWith(color: AppColors.muted),
                ),
              ],
              if (action != null) ...[const SizedBox(height: 18), action!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Initials for a person, without a leading "Dr".
class PersonAvatar extends StatelessWidget {
  final String name;
  final double size;
  const PersonAvatar(this.name, {super.key, this.size = 48});

  static String initials(String name) {
    final parts = name
        .replaceFirst(RegExp(r'^\s*dr\.?\s+', caseSensitive: false), '')
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    final first = parts.first.characters.first;
    final last = parts.length > 1 ? parts.last.characters.first : '';
    return '$first$last'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppColors.primarySoft,
        shape: BoxShape.circle,
      ),
      child: Text(
        initials(name),
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          color: AppColors.primary,
          fontSize: size * 0.36,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

/// Icon followed by a short fact.
class DetailLine extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  const DetailLine(
    this.icon,
    this.text, {
    super.key,
    this.color = AppColors.ink,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 18, color: AppColors.muted),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: TextStyle(color: color)),
        ),
      ],
    ),
  );
}

/// Label above its value, for health facts.
class Fact extends StatelessWidget {
  final String label;
  final String value;
  const Fact(this.label, this.value, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        Text(value, style: Theme.of(context).textTheme.titleMedium),
      ],
    ),
  );
}

/// Rating drawn with icons and read aloud as "4 out of 5 stars".
class Stars extends StatelessWidget {
  final int value;
  const Stars(this.value, {super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$value out of 5 stars',
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          Icon(
            i <= value ? Icons.star_rounded : Icons.star_outline_rounded,
            size: 20,
            color: AppColors.star,
          ),
      ],
    ),
  );
}

/// Result banner for screenings and risk estimates.
class ResultBanner extends StatelessWidget {
  final String title;
  final String subtitle;
  final Color color;
  final IconData? icon;
  final String? figure;
  const ResultBanner({
    super.key,
    required this.title,
    required this.subtitle,
    required this.color,
    this.icon,
    this.figure,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        if (figure != null)
          Text(
            figure!,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 38,
              height: 1.1,
              fontWeight: FontWeight.w700,
            ),
          ),
        if (icon != null) Icon(icon, color: Colors.white, size: 34),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  height: 1.25,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(subtitle, style: const TextStyle(color: Colors.white)),
            ],
          ),
        ),
      ],
    ),
  );
}
