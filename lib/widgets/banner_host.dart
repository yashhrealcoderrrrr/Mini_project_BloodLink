import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme.dart';

/// Shows a dark rounded banner at the top for a few seconds when AppState emits one.
/// Place as a direct child of a Stack.
class BannerHost extends StatefulWidget {
  const BannerHost({super.key, required this.onOpen});

  /// Called when the banner is tapped (the banner is dismissed first).
  final void Function(AppBannerEvent event) onOpen;

  @override
  State<BannerHost> createState() => _BannerHostState();
}

class _BannerHostState extends State<BannerHost> {
  StreamSubscription<AppBannerEvent?>? _sub;
  Timer? _timer;
  AppBannerEvent? _current;

  @override
  void initState() {
    super.initState();
    _sub = context.read<AppState>().banners.listen(_onEvent);
  }

  void _onEvent(AppBannerEvent? e) {
    _timer?.cancel();
    if (!mounted) return;
    setState(() => _current = e);
    if (e != null) {
      _timer = Timer(Duration(milliseconds: e.durationMs), () {
        if (mounted) setState(() => _current = null);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final e = _current;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        bottom: false,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          transitionBuilder: (child, anim) => SlideTransition(
            position: Tween<Offset>(begin: const Offset(0, -0.6), end: Offset.zero).animate(anim),
            child: FadeTransition(opacity: anim, child: child),
          ),
          child: e == null
              ? const SizedBox.shrink(key: ValueKey('none'))
              : Padding(
                  key: ValueKey('${e.title}|${e.text}'),
                  padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
                  child: Material(
                    color: BL.ink,
                    elevation: 8,
                    borderRadius: BorderRadius.circular(18),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () {
                        _timer?.cancel();
                        setState(() => _current = null);
                        widget.onOpen(e);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        child: Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: BL.blood,
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: const Icon(Icons.water_drop, color: Colors.white, size: 20),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    e.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: bodyText(size: 13.5, weight: FontWeight.w700, color: Colors.white),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    e.text,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: bodyText(size: 13, color: const Color(0xFFE6D5D8)),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}
