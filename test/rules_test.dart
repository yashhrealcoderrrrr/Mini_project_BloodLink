import 'package:flutter_test/flutter_test.dart';

import 'package:bloodlink/engine/geohash.dart';
import 'package:bloodlink/engine/places.dart';
import 'package:bloodlink/engine/rules.dart';

void main() {
  group('canDonate', () {
    const expected = <String, List<String>>{
      'O+': ['O+', 'A+', 'B+', 'AB+'],
      'A+': ['A+', 'AB+'],
      'B+': ['B+', 'AB+'],
      'AB+': ['AB+'],
      'O-': ['O+', 'A+', 'B+', 'AB+', 'O-', 'A-', 'B-', 'AB-'],
      'A-': ['A+', 'AB+', 'A-', 'AB-'],
      'B-': ['B+', 'AB+', 'B-', 'AB-'],
      'AB-': ['AB+', 'AB-'],
    };

    test('matches the compatibility table', () {
      for (final d in kGroups) {
        final got = kGroups.where((r) => canDonate(d, r)).toSet();
        expect(got, expected[d]!.toSet(), reason: 'donor $d');
      }
    });

    test('rejects empty groups', () {
      expect(canDonate('', 'O+'), isFalse);
      expect(canDonate('O+', ''), isFalse);
    });
  });

  group('distanceKm', () {
    test('zero for the same point', () {
      expect(distanceKm(17.4, 78.4, 17.4, 78.4), closeTo(0, 1e-9));
    });

    test('about 111 km per degree of latitude', () {
      expect(distanceKm(17, 78, 18, 78), closeTo(111.2, 0.5));
    });

    test('NIMS to Gandhi Hospital is a few km', () {
      final d = distanceKm(kHospitals[0].lat, kHospitals[0].lng, kHospitals[1].lat, kHospitals[1].lng);
      expect(d, greaterThan(3));
      expect(d, lessThan(8));
    });
  });

  group('eligibility', () {
    test('null is eligible', () {
      expect(isEligibleDate(null), isTrue);
    });

    test('recent donation is not eligible, old one is', () {
      final recent = dateStr(DateTime.now().subtract(const Duration(days: 10)));
      final old = dateStr(DateTime.now().subtract(const Duration(days: 120)));
      expect(isEligibleDate(recent), isFalse);
      expect(isEligibleDate(old), isTrue);
    });

    test('daysSince and nextEligibleDate', () {
      final d = dateStr(DateTime.now().subtract(const Duration(days: 30)));
      expect(daysSince(d), 30);
      expect(daysSince(todayStr()), 0);
      expect(nextEligibleDate('2026-01-01'), '2026-04-01');
      expect(nextEligibleDate(null), todayStr());
    });
  });

  group('formatting', () {
    test('niceDate', () {
      expect(niceDate('2026-11-15'), '15 Nov 2026');
      expect(niceDate('2026-01-05'), '5 Jan 2026');
    });

    test('fmtPhone and validation', () {
      expect(fmtPhone('9876543210'), '+91 98765 43210');
      expect(isValidIndianMobile('9876543210'), isTrue);
      expect(isValidIndianMobile('5876543210'), isFalse);
      expect(isValidIndianMobile('98765'), isFalse);
      expect(isValidIndianMobile('98765432101'), isFalse);
    });

    test('plural and round1', () {
      expect(plural(1, 'unit'), '1 unit');
      expect(plural(2, 'unit'), '2 units');
      expect(round1(3.14159), 3.1);
    });

    test('agoText and clockText', () {
      final now = DateTime.now().millisecondsSinceEpoch;
      expect(agoText(now - 5000), endsWith('s ago'));
      expect(agoText(now - 3 * 60000), '3 min ago');
      expect(agoText(now - 2 * 3600000), '2 h ago');
      expect(agoText(now - 4 * 86400000), '4 d ago');
      expect(clockText(now), matches(RegExp(r'^\d\d:\d\d:\d\d$')));
    });
  });

  group('geohash', () {
    test('known value', () {
      expect(geohashEncode(57.64911, 10.40744, precision: 11), 'u4pruydqqvj');
    });

    test('default precision is 9', () {
      expect(geohashEncode(17.4279, 78.4510).length, 9);
    });

    test('query prefixes include the centre cell and are unique', () {
      final lat = kCity.lat;
      final lng = kCity.lng;
      final prefixes = geohashQueryPrefixes(lat, lng, 20);
      expect(prefixes, contains(geohashEncode(lat, lng, precision: 3)));
      expect(prefixes.toSet().length, prefixes.length);
      expect(prefixes.every((p) => p.length == 3), isTrue);
    });
  });
}
