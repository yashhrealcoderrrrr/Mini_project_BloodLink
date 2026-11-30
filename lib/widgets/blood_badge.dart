import 'package:flutter/material.dart';

import '../theme.dart';

enum BadgeSize { sm, md, lg }

/// Big red blood group tile.
class BloodBadge extends StatelessWidget {
  const BloodBadge(
    this.group, {
    super.key,
    this.size = BadgeSize.md,
    this.dim = false,
    this.inverse = false,
  });

  final String group;
  final BadgeSize size;
  final bool dim;
  final bool inverse;

  @override
  Widget build(BuildContext context) {
    double box;
    double font;
    double radius;
    switch (size) {
      case BadgeSize.sm:
        box = 38;
        font = 15;
        radius = 11;
        break;
      case BadgeSize.lg:
        box = 72;
        font = 30;
        radius = 20;
        break;
      case BadgeSize.md:
        box = 52;
        font = 21;
        radius = 14;
        break;
    }
    Color bg = BL.blood;
    Color fg = Colors.white;
    if (dim) {
      bg = BL.bloodTint;
      fg = BL.blood;
    } else if (inverse) {
      bg = Colors.white;
      fg = BL.blood;
    }
    return Container(
      width: box,
      height: box,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(radius)),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          group,
          style: displayText(size: font, weight: FontWeight.w800, color: fg, letterSpacing: -font * 0.02),
        ),
      ),
    );
  }
}
