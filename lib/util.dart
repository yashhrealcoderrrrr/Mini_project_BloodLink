import 'package:url_launcher/url_launcher.dart';

import 'data/backend.dart';
import 'engine/rules.dart';

/// User facing text for an exception (BackendException carries a readable message).
String errText(Object e, String fallback) {
  if (e is BackendException) {
    return e.message.isEmpty ? fallback : e.message;
  }
  return fallback;
}

/// 3.0 -> "3", 3.4 -> "3.4" (matches how the web prototype prints distances).
String kmText(double v) {
  if (v == v.roundToDouble()) return v.round().toString();
  return v.toStringAsFixed(1);
}

String firstName(String name) {
  final parts = name.trim().split(RegExp(r'\s+'));
  return parts.isEmpty ? name : parts.first;
}

/// "15 Nov 2026" for the date a donor becomes eligible again, or "" when eligible now.
String eligibleFromText(String? lastDonation) {
  final n = nextEligibleDate(lastDonation);
  if (n == null) return '';
  return niceDate(n);
}

Future<bool> openUrl(String url) async {
  try {
    return await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}
