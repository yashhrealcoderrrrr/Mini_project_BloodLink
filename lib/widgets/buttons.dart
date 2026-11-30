import 'package:flutter/material.dart';

import '../theme.dart';

enum BtnKind { primary, ghost, ok, danger, light }

/// Prototype style button: 48 tall (40 small), radius 14 (12 small).
class BlButton extends StatelessWidget {
  const BlButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = BtnKind.primary,
    this.small = false,
    this.icon,
    this.expand = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final BtnKind kind;
  final bool small;
  final IconData? icon;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final double h = small ? 40 : 48;
    final shapeBase = RoundedRectangleBorder(borderRadius: BorderRadius.circular(small ? 12 : 14));
    final size = Size(expand ? double.infinity : 0, h);
    final pad = const EdgeInsets.symmetric(horizontal: 16);
    final txt = bodyText(size: small ? 14 : 15, weight: FontWeight.w700);

    final content = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[Icon(icon, size: 18), const SizedBox(width: 8)],
        Flexible(child: Text(label, textAlign: TextAlign.center)),
      ],
    );

    switch (kind) {
      case BtnKind.ghost:
        return OutlinedButton(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            foregroundColor: BL.ink,
            disabledForegroundColor: const Color(0xFFA99DA0),
            backgroundColor: Colors.transparent,
            side: const BorderSide(color: BL.line, width: 1.5),
            minimumSize: size,
            padding: pad,
            shape: shapeBase,
            textStyle: txt,
          ),
          child: content,
        );
      case BtnKind.danger:
        return OutlinedButton(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            foregroundColor: BL.blood,
            disabledForegroundColor: const Color(0xFFD9A0A5),
            backgroundColor: Colors.transparent,
            side: const BorderSide(color: Color(0xFFF0C4C8), width: 1.5),
            minimumSize: size,
            padding: pad,
            shape: shapeBase,
            textStyle: txt,
          ),
          child: content,
        );
      case BtnKind.light:
        return FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: BL.blood,
            disabledBackgroundColor: const Color(0x80FFFFFF),
            disabledForegroundColor: BL.blood,
            minimumSize: size,
            padding: pad,
            shape: shapeBase,
            textStyle: txt,
          ),
          child: content,
        );
      case BtnKind.ok:
      case BtnKind.primary:
        final Color bg = kind == BtnKind.ok ? BL.ok : BL.blood;
        return FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: bg,
            foregroundColor: Colors.white,
            disabledBackgroundColor: bg.withValues(alpha: 0.5),
            disabledForegroundColor: Colors.white,
            minimumSize: size,
            padding: pad,
            shape: shapeBase,
            textStyle: txt,
          ),
          child: content,
        );
    }
  }
}

/// Underlined red text button.
class LinkButton extends StatelessWidget {
  const LinkButton({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: BL.blood,
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 0),
        minimumSize: const Size(0, 36),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        alignment: Alignment.centerLeft,
      ),
      child: Text(
        label,
        textAlign: TextAlign.left,
        style: bodyText(size: 14, weight: FontWeight.w700, color: BL.blood).copyWith(
          decoration: TextDecoration.underline,
        ),
      ),
    );
  }
}
