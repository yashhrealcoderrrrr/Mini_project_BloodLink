import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/app_card.dart';

/// Red brand header with a paper coloured sheet at the bottom (login and setup).
class AuthChrome extends StatelessWidget {
  const AuthChrome({
    super.key,
    required this.title,
    required this.subtitle,
    required this.sheetTitle,
    required this.children,
  });

  final String title;
  final String subtitle;
  final String sheetTitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    return Scaffold(
      backgroundColor: BL.blood,
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 44, 24, 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.water_drop, color: Colors.white, size: 54),
                          const SizedBox(height: 14),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              title,
                              maxLines: 1,
                              style: displayText(
                                size: 52,
                                weight: FontWeight.w800,
                                color: Colors.white,
                                letterSpacing: -1.5,
                                height: 1.05,
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 300),
                            child: Text(
                              subtitle,
                              style: bodyText(size: 17, color: BL.bloodSoftText, height: 1.3),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: EdgeInsets.fromLTRB(20, 24, 20, 26 + bottomInset),
                      decoration: const BoxDecoration(
                        color: BL.paper,
                        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(sheetTitle, style: displayText(size: 22, weight: FontWeight.w700)),
                          const SizedBox(height: 16),
                          ...spaced(children, 16),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
