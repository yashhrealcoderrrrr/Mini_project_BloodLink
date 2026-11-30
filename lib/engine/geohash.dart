// Standard geohash (base32) encoding and query-prefix helper. Pure Dart.
import 'dart:math' as math;

const String _base32 = '0123456789bcdefghjkmnpqrstuvwxyz';

String geohashEncode(double lat, double lng, {int precision = 9}) {
  var latMin = -90.0, latMax = 90.0, lngMin = -180.0, lngMax = 180.0;
  var bit = 0;
  var ch = 0;
  var even = true;
  final out = StringBuffer();
  var written = 0;
  while (written < precision) {
    if (even) {
      final mid = (lngMin + lngMax) / 2;
      if (lng >= mid) {
        ch = ch * 2 + 1;
        lngMin = mid;
      } else {
        ch = ch * 2;
        lngMax = mid;
      }
    } else {
      final mid = (latMin + latMax) / 2;
      if (lat >= mid) {
        ch = ch * 2 + 1;
        latMin = mid;
      } else {
        ch = ch * 2;
        latMax = mid;
      }
    }
    even = !even;
    bit++;
    if (bit == 5) {
      out.write(_base32[ch]);
      written++;
      bit = 0;
      ch = 0;
    }
  }
  return out.toString();
}

/// De-duplicated precision-3 hashes of the centre and the 4 corners of the bounding box
/// around (lat, lng) with the given radius. Callers query each prefix range and filter by distance.
List<String> geohashQueryPrefixes(double lat, double lng, double radiusKm) {
  final dLat = radiusKm / 110.574;
  final cosLat = math.cos(lat * math.pi / 180);
  final dLng = radiusKm / (111.320 * (cosLat.abs() < 1e-6 ? 1e-6 : cosLat));

  double clampLat(double v) => v > 90 ? 90 : (v < -90 ? -90 : v);
  double wrapLng(double v) {
    var x = v;
    while (x > 180) {
      x -= 360;
    }
    while (x < -180) {
      x += 360;
    }
    return x;
  }

  final points = <List<double>>[
    [lat, lng],
    [lat + dLat, lng + dLng],
    [lat + dLat, lng - dLng],
    [lat - dLat, lng + dLng],
    [lat - dLat, lng - dLng],
  ];
  final seen = <String>[];
  for (final p in points) {
    final h = geohashEncode(clampLat(p[0]), wrapLng(p[1]), precision: 3);
    if (!seen.contains(h)) seen.add(h);
  }
  return seen;
}
