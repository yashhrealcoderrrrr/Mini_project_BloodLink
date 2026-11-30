// Pure matching rules and formatting helpers shared by both backends and the UI.
import 'dart:math' as math;

const List<String> kGroups = ['O+', 'A+', 'B+', 'AB+', 'O-', 'A-', 'B-', 'AB-'];
const List<int> kRadii = [5, 10, 20]; // km, search radius per stage
const int kEligibleAfterDays = 90; // minimum gap between donations

const Map<String, String> kUrgency = {
  'critical': 'Critical, within 2 hours',
  'urgent': 'Urgent, today',
  'planned': 'Planned, this week',
};

String _pad(int n) => n.toString().padLeft(2, '0');

/// Local calendar date as YYYY-MM-DD.
String dateStr(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${_pad(d.month)}-${_pad(d.day)}';

String todayStr() => dateStr(DateTime.now());

/// Parses YYYY-MM-DD into a UTC midnight DateTime (so day arithmetic ignores DST).
DateTime _parseDay(String s) {
  final parts = s.split('-');
  return DateTime.utc(int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]));
}

int daysSince(String yyyyMmDd) {
  final today = _parseDay(todayStr());
  final then = _parseDay(yyyyMmDd);
  return today.difference(then).inDays;
}

/// A donor can give to a recipient when the donor has no antigen the recipient lacks.
bool canDonate(String? donorGroup, String? recipientGroup) {
  if (donorGroup == null || recipientGroup == null) return false;
  if (donorGroup.isEmpty || recipientGroup.isEmpty) return false;
  String abo(String g) => g.replaceAll('+', '').replaceAll('-', '');
  final d = abo(donorGroup);
  final r = abo(recipientGroup);
  final aboOk = d == 'O' || d == r || r == 'AB';
  final rhOk = donorGroup.endsWith('-') || recipientGroup.endsWith('+');
  return aboOk && rhOk;
}

/// Haversine great-circle distance in km.
double distanceKm(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371.0;
  double rad(double x) => x * math.pi / 180;
  final dLat = rad(lat2 - lat1);
  final dLng = rad(lng2 - lng1);
  final sLat = math.sin(dLat / 2);
  final sLng = math.sin(dLng / 2);
  final h = sLat * sLat + math.cos(rad(lat1)) * math.cos(rad(lat2)) * sLng * sLng;
  return 2 * r * math.asin(math.sqrt(h));
}

/// True when there is no last donation or it was at least 90 days ago.
bool isEligibleDate(String? lastDonation) {
  if (lastDonation == null || lastDonation.isEmpty) return true;
  return daysSince(lastDonation) >= kEligibleAfterDays;
}

/// Date (YYYY-MM-DD) from which the donor may give again; today when never donated.
String? nextEligibleDate(String? lastDonation) {
  if (lastDonation == null || lastDonation.isEmpty) return todayStr();
  final d = _parseDay(lastDonation).add(const Duration(days: kEligibleAfterDays));
  return '${d.year.toString().padLeft(4, '0')}-${_pad(d.month)}-${_pad(d.day)}';
}

const List<String> _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "15 Nov 2026"
String niceDate(String yyyyMmDd) {
  final d = _parseDay(yyyyMmDd);
  return '${d.day} ${_months[d.month - 1]} ${d.year}';
}

/// "12s ago", "3 min ago", "2 h ago", "4 d ago"
String agoText(int ms) {
  final diff = DateTime.now().millisecondsSinceEpoch - ms;
  var s = (diff / 1000).round();
  if (s < 0) s = 0;
  if (s < 60) return '${s}s ago';
  if (s < 3600) return '${s ~/ 60} min ago';
  if (s < 86400) return '${s ~/ 3600} h ago';
  return '${s ~/ 86400} d ago';
}

/// "17:40:31" in local time.
String clockText(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${_pad(d.hour)}:${_pad(d.minute)}:${_pad(d.second)}';
}

/// "+91 98765 43210"
String fmtPhone(String phone10) {
  final s = phone10;
  if (s.length <= 5) return '+91 $s';
  return '+91 ${s.substring(0, 5)} ${s.substring(5)}';
}

final RegExp _indianMobile = RegExp(r'^[6-9][0-9]{9}$');

bool isValidIndianMobile(String s) => _indianMobile.hasMatch(s);

/// "1 unit", "2 units"
String plural(int n, String word) => '$n $word${n == 1 ? '' : 's'}';

double round1(double v) => (v * 10).round() / 10;
