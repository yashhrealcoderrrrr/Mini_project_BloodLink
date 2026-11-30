import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme.dart';

/// Small dark pill near the bottom showing AppState.toast. Place as a direct child of a Stack.
class ToastHost extends StatelessWidget {
  const ToastHost({super.key});

  @override
  Widget build(BuildContext context) {
    final toast = context.read<AppState>().toast;
    return Positioned(
      left: 16,
      right: 16,
      bottom: 92,
      child: IgnorePointer(
        child: ValueListenableBuilder<String?>(
          valueListenable: toast,
          builder: (context, msg, _) {
            return AnimatedOpacity(
              opacity: msg == null ? 0 : 1,
              duration: const Duration(milliseconds: 200),
              child: msg == null
                  ? const SizedBox.shrink()
                  : Center(
                      child: Material(
                        color: BL.ink,
                        borderRadius: BorderRadius.circular(22),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          child: Text(
                            msg,
                            textAlign: TextAlign.center,
                            style: bodyText(size: 13.5, weight: FontWeight.w600, color: Colors.white),
                          ),
                        ),
                      ),
                    ),
            );
          },
        ),
      ),
    );
  }
}
