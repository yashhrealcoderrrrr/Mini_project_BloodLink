import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../engine/rules.dart';
import '../models/models.dart';
import '../theme.dart';

const List<double> _kZoom = [8, 13, 20];

const Color _cNotified = Color(0xFFFF4D5E);
const Color _cSeen = Color(0xFFFFB547);
const Color _cAccepted = Color(0xFF2FD08A);
const Color _cGrey = Color(0xFF8A6A70);
const Color _cDim = Color(0xFF5C3A42);

/// Dark radar panel with the search rings, donor dots and a legend.
class Radar extends StatefulWidget {
  const Radar({
    super.key,
    required this.req,
    required this.donors,
    required this.responses,
  });

  final BloodRequest req;
  final List<PublicDonor> donors;
  final List<DonorResponse> responses;

  @override
  State<Radar> createState() => _RadarState();
}

class _RadarState extends State<Radar> with SingleTickerProviderStateMixin {
  late final AnimationController _anim =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 3600));
  bool _noAnim = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _noAnim = MediaQuery.of(context).disableAnimations;
    _sync();
  }

  @override
  void didUpdateWidget(covariant Radar oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    final run = widget.req.status == 'searching' && !_noAnim;
    if (run && !_anim.isAnimating) {
      _anim.repeat();
    } else if (!run && _anim.isAnimating) {
      _anim.stop();
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final byDonor = <String, DonorResponse>{};
    for (final r in widget.responses) {
      byDonor[r.donorId] = r;
    }
    final radius = kRadii[widget.req.stage.clamp(0, 2).toInt()];
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
      decoration: BoxDecoration(color: BL.radar, borderRadius: BorderRadius.circular(22)),
      child: Column(
        children: [
          Semantics(
            label: 'Map of donors around the hospital. Current search radius $radius km.',
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: AspectRatio(
                aspectRatio: 1,
                child: CustomPaint(
                  painter: _RadarPainter(
                    req: widget.req,
                    donors: widget.donors,
                    byDonor: byDonor,
                    anim: _anim,
                    searching: widget.req.status == 'searching',
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          const _Legend(),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  Widget _item(String text, Color color, {bool hollow = false}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: hollow ? Colors.transparent : color,
            shape: BoxShape.circle,
            border: hollow ? Border.all(color: color, width: 1.5) : null,
          ),
        ),
        const SizedBox(width: 5),
        Text(text, style: bodyText(size: 11.5, color: const Color(0xFFD7B9BE))),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 12,
      runSpacing: 6,
      children: [
        _item('Alert sent', _cNotified),
        _item('Seen', _cSeen),
        _item('Accepted', _cAccepted),
        _item('Declined', _cGrey),
        _item('Not eligible', _cGrey, hollow: true),
      ],
    );
  }
}

class _Dot {
  _Dot(this.prio, this.x, this.y, this.kind);
  final int prio;
  final double x;
  final double y;
  // 0 dim, 1 grey, 2 seen, 3 notified, 4 accepted, 5 hollow
  final int kind;
}

class _RadarPainter extends CustomPainter {
  _RadarPainter({
    required this.req,
    required this.donors,
    required this.byDonor,
    required this.anim,
    required this.searching,
  }) : super(repaint: anim);

  final BloodRequest req;
  final List<PublicDonor> donors;
  final Map<String, DonorResponse> byDonor;
  final Animation<double> anim;
  final bool searching;

  static const double _c = 160;

  @override
  void paint(Canvas canvas, Size size) {
    final stage = req.stage.clamp(0, 2).toInt();
    final radius = kRadii[stage];
    final s = 150 / _kZoom[stage];
    final rr = radius * s;

    canvas.save();
    final scale = size.width / 320;
    canvas.scale(scale, scale);

    // background fill (rounded panel colour)
    canvas.drawRect(const Rect.fromLTWH(0, 0, 320, 320), Paint()..color = BL.radar);

    const centre = Offset(_c, _c);

    // shaded current circle
    canvas.drawCircle(centre, rr, Paint()..color = BL.blood.withValues(alpha: 0.22));

    // rings
    for (final k in kRadii) {
      final cur = k == radius;
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = cur ? 1.8 : 1
        ..color = cur ? _cNotified : _cDim;
      if (cur) {
        canvas.drawCircle(centre, k * s, p);
      } else {
        _dashedCircle(canvas, centre, k * s, p);
      }
    }

    // sweep
    if (searching) {
      canvas.save();
      canvas.translate(_c, _c);
      canvas.rotate(anim.value * 2 * math.pi);
      final path = Path()
        ..moveTo(0, 0)
        ..lineTo(0, -rr)
        ..arcTo(Rect.fromCircle(center: Offset.zero, radius: rr), -math.pi / 2, 0.7, false)
        ..close();
      canvas.drawPath(path, Paint()..color = _cNotified.withValues(alpha: 0.28));
      canvas.restore();
    }

    // dots
    final dots = <_Dot>[];
    final hLat = req.hospital.lat;
    final hLng = req.hospital.lng;
    for (final u in donors) {
      final g = u.group;
      if (!u.isDonor || u.id == req.requesterId || g == null || !canDonate(g, req.group)) continue;
      final d = distanceKm(hLat, hLng, u.lat, u.lng);
      if (d > 20 || d * s > 215) continue;
      final kx = (u.lng - hLng) * math.cos(hLat * math.pi / 180) * 111.32;
      final ky = (u.lat - hLat) * 110.57;
      final x = _c + kx * s;
      final y = _c - ky * s;
      final r = byDonor[u.id];
      if (r != null) {
        if (r.status == 'accepted' || r.status == 'completed') {
          dots.add(_Dot(3, x, y, 4));
        } else if (r.status == 'notified') {
          dots.add(_Dot(2, x, y, 3));
        } else if (r.status == 'seen') {
          dots.add(_Dot(2, x, y, 2));
        } else {
          dots.add(_Dot(1, x, y, 1));
        }
      } else if (d <= radius && (!u.available || !isEligibleDate(u.lastDonation))) {
        dots.add(_Dot(0, x, y, 5));
      } else {
        dots.add(_Dot(0, x, y, 0));
      }
    }
    dots.sort((a, b) => a.prio.compareTo(b.prio));
    final pulse = (anim.value * 3) % 1.0;
    for (final d in dots) {
      final o = Offset(d.x, d.y);
      switch (d.kind) {
        case 4:
          canvas.drawCircle(o, 7, Paint()..color = _cAccepted);
          canvas.drawCircle(
              o,
              7,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 2
                ..color = Colors.white);
          break;
        case 3:
          if (searching) {
            canvas.drawCircle(
                o,
                4 + pulse * 7,
                Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 1.5
                  ..color = _cNotified.withValues(alpha: 0.6 * (1 - pulse)));
          }
          canvas.drawCircle(o, 4, Paint()..color = _cNotified);
          break;
        case 2:
          canvas.drawCircle(o, 4.5, Paint()..color = _cSeen);
          break;
        case 1:
          canvas.drawCircle(o, 3.5, Paint()..color = _cGrey);
          break;
        case 5:
          canvas.drawCircle(
              o,
              3.5,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.5
                ..color = _cGrey);
          break;
        default:
          canvas.drawCircle(o, 2, Paint()..color = _cDim);
      }
    }

    // ring labels
    for (final k in kRadii) {
      if (k * s >= 150) continue;
      final cur = k == radius;
      _label(canvas, '$k km', _c, _c - k * s + 15, cur ? const Color(0xFFFFC9CE) : const Color(0xFF9C7A80));
    }

    // hospital marker
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(_c - 9, _c - 9, 18, 18), const Radius.circular(5)),
      Paint()..color = Colors.white,
    );
    final plus = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = BL.blood;
    canvas.drawLine(const Offset(_c, _c - 5.5), const Offset(_c, _c + 5.5), plus);
    canvas.drawLine(const Offset(_c - 5.5, _c), const Offset(_c + 5.5, _c), plus);

    canvas.restore();
  }

  void _dashedCircle(Canvas canvas, Offset c, double r, Paint p) {
    if (r <= 0) return;
    const dash = 3.0;
    const gap = 5.0;
    final n = ((2 * math.pi * r) / (dash + gap)).floor();
    final rect = Rect.fromCircle(center: c, radius: r);
    for (var i = 0; i < n; i++) {
      final start = i * (dash + gap) / r;
      canvas.drawArc(rect, start, dash / r, false, p);
    }
  }

  void _label(Canvas canvas, String text, double cx, double baseline, Color color) {
    final outline = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          foreground: Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..color = BL.radar,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final fill = TextPainter(
      text: TextSpan(text: text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
      textDirection: TextDirection.ltr,
    )..layout();
    final off = Offset(cx - fill.width / 2, baseline - fill.height + 2);
    outline.paint(canvas, off);
    fill.paint(canvas, off);
  }

  @override
  bool shouldRepaint(covariant _RadarPainter oldDelegate) => true;
}
