import 'package:flutter/material.dart';

import '../theme.dart';

/// Inserts [gap] pixels between widgets.
List<Widget> spaced(List<Widget> children, [double gap = 12]) {
  final out = <Widget>[];
  for (var i = 0; i < children.length; i++) {
    if (i > 0) out.add(SizedBox(height: gap));
    out.add(children[i]);
  }
  return out;
}

/// Left aligned column with spacing, shrink wrapped vertically.
Widget vstack(List<Widget> children, {double gap = 10}) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: spaced(children, gap),
  );
}

/// Rounded white card (hero = blood red, soft = blood tint).
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.onTap,
    this.hero = false,
    this.soft = false,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final VoidCallback? onTap;
  final bool hero;
  final bool soft;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final Color bg = hero ? BL.blood : (soft ? BL.bloodTint : BL.surface);
    final Color border = hero ? BL.blood : (soft ? BL.bloodBorder : BL.line);
    final inner = Padding(padding: padding, child: child);
    return Material(
      color: bg,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(BL.radius),
        side: BorderSide(color: border),
      ),
      child: onTap == null ? inner : InkWell(onTap: onTap, child: inner),
    );
  }
}

/// Scrolling page body with the prototype's paddings and spacing.
class PageList extends StatelessWidget {
  const PageList({super.key, required this.children, this.gap = 14, this.bottom = 28});

  final List<Widget> children;
  final double gap;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: EdgeInsets.fromLTRB(16, 16, 16, bottom),
        children: spaced(children, gap),
      ),
    );
  }
}

/// Page heading: title, optional sub line, optional trailing widget.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({super.key, required this.title, this.sub, this.trailing});

  final String title;
  final String? sub;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: displayText(size: 26, weight: FontWeight.w800, height: 1.1)),
              if (sub != null) ...[
                const SizedBox(height: 4),
                Text(sub!, style: bodyText(size: 13, color: BL.muted)),
              ],
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 12), trailing!],
      ],
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: bodyText(size: 12, weight: FontWeight.w700, color: BL.muted, letterSpacing: 0.8),
    );
  }
}

/// Equal width columns that wrap, safe at any width.
class FlexGrid extends StatelessWidget {
  const FlexGrid({super.key, required this.columns, required this.children, this.gap = 8});

  final int columns;
  final double gap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = (c.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [for (final ch in children) SizedBox(width: w, child: ch)],
      );
    });
  }
}

/// Label / value rows (the prototype's dl.kv).
class KvList extends StatelessWidget {
  const KvList(this.rows, {super.key});
  final List<List<String>> rows;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: spaced([
        for (final r in rows)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(r[0], style: bodyText(size: 14, color: BL.muted)),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  r[1],
                  textAlign: TextAlign.right,
                  style: bodyText(size: 14, weight: FontWeight.w600),
                ),
              ),
            ],
          ),
      ], 6),
    );
  }
}

/// Bordered list row (the prototype's .item).
class ItemRow extends StatelessWidget {
  const ItemRow({
    super.key,
    this.leading,
    required this.child,
    this.trailing,
    this.accepted = false,
    this.onTap,
  });

  final Widget? leading;
  final Widget child;
  final Widget? trailing;
  final bool accepted;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 12)],
          Expanded(child: child),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ],
      ),
    );
    return Material(
      color: accepted ? BL.okTint : BL.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: accepted ? BL.okBorder : BL.line),
      ),
      child: onTap == null ? row : InkWell(onTap: onTap, child: row),
    );
  }
}

/// Bold name line + muted small lines, used inside ItemRow.
class ItemText extends StatelessWidget {
  const ItemText(this.name, {super.key, this.lines = const []});
  final String name;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(name, style: bodyText(size: 15, weight: FontWeight.w700)),
        for (final l in lines) Text(l, style: bodyText(size: 13, color: BL.muted)),
      ],
    );
  }
}

/// Centered icon + message, for empty states.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.message, this.action});

  final IconData icon;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 10),
      child: Column(
        children: [
          Icon(icon, size: 42, color: const Color(0xFFD5C3C7)),
          const SizedBox(height: 10),
          Text(message, textAlign: TextAlign.center, style: bodyText(size: 15, color: BL.muted)),
          if (action != null) ...[const SizedBox(height: 12), action!],
        ],
      ),
    );
  }
}
