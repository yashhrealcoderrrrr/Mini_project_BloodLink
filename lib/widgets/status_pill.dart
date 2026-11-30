import 'package:flutter/material.dart';

import '../models/models.dart';
import '../theme.dart';

enum PillTone { neutral, ok, warn, red }

/// Small rounded status pill with a leading dot.
class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.tone = PillTone.neutral, this.live = false});

  final String text;
  final PillTone tone;
  final bool live;

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color fg;
    switch (tone) {
      case PillTone.ok:
        bg = BL.okTint;
        fg = BL.ok;
        break;
      case PillTone.warn:
        bg = BL.warnTint;
        fg = BL.warn;
        break;
      case PillTone.red:
        bg = BL.bloodTint;
        fg = BL.blood;
        break;
      case PillTone.neutral:
        bg = BL.pillBg;
        fg = BL.muted;
        break;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Dot(color: fg, live: live),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: bodyText(size: 12, weight: FontWeight.w700, color: fg),
            ),
          ),
        ],
      ),
    );
  }
}

class _Dot extends StatefulWidget {
  const _Dot({required this.color, required this.live});
  final Color color;
  final bool live;

  @override
  State<_Dot> createState() => _DotState();
}

class _DotState extends State<_Dot> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));
  bool _noAnim = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _noAnim = MediaQuery.of(context).disableAnimations;
    _sync();
  }

  @override
  void didUpdateWidget(covariant _Dot oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    final run = widget.live && !_noAnim;
    if (run && !_c.isAnimating) {
      _c.repeat(reverse: true);
    } else if (!run && _c.isAnimating) {
      _c.stop();
      _c.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dot = Container(
      width: 7,
      height: 7,
      decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
    );
    if (!widget.live) return dot;
    return FadeTransition(opacity: Tween<double>(begin: 1, end: 0.25).animate(_c), child: dot);
  }
}

/// Pill for a request's status.
class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.request, this.label});

  final BloodRequest request;
  final String? label;

  @override
  Widget build(BuildContext context) {
    String text;
    PillTone tone;
    bool live = false;
    switch (request.status) {
      case 'searching':
        text = 'Searching';
        tone = PillTone.red;
        live = true;
        break;
      case 'matched':
        text = 'Donor found';
        tone = PillTone.ok;
        break;
      case 'fulfilled':
        text = 'Completed';
        tone = PillTone.ok;
        break;
      case 'cancelled':
        text = 'Cancelled';
        tone = PillTone.neutral;
        break;
      case 'expired':
        text = 'No donor found';
        tone = PillTone.warn;
        break;
      default:
        return const SizedBox.shrink();
    }
    return Pill(label ?? text, tone: tone, live: live);
  }
}
