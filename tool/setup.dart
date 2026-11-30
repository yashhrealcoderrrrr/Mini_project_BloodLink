// Platform setup for BloodLink. Run from the project root, AFTER:
//   flutter create . --platforms=android,ios,web --project-name bloodlink --org com.bloodlink
// then:
//   dart run tool/setup.dart
// Idempotent: safe to run any number of times.
import 'dart:io';

final List<String> _changes = <String>[];
final List<String> _unchanged = <String>[];
final List<String> _warnings = <String>[];

void main() {
  final hasAndroid = Directory('android').existsSync();
  final hasIos = Directory('ios').existsSync();
  if (!hasAndroid || !hasIos) {
    stderr.writeln('The ${!hasAndroid ? 'android/' : ''}${(!hasAndroid && !hasIos) ? ' and ' : ''}'
        '${!hasIos ? 'ios/' : ''} folder is missing.');
    stderr.writeln('Run this from the project root after creating the platform folders:');
    stderr.writeln('  flutter create . --platforms=android,ios,web --project-name bloodlink --org com.bloodlink');
    stderr.writeln('Then run again: dart run tool/setup.dart');
    exit(1);
  }

  // `flutter create` adds a counter-app test that references MyApp, which does not exist here.
  final defaultTest = File('test/widget_test.dart');
  if (defaultTest.existsSync() && defaultTest.readAsStringSync().contains('MyApp')) {
    defaultTest.deleteSync();
    _changes.add('test/widget_test.dart: removed the default counter-app test');
  }

  _setupGradle();
  _setupManifest();
  _setupPlist();
  _setupPodfile();

  stdout.writeln('');
  stdout.writeln('BloodLink platform setup');
  stdout.writeln('------------------------');
  if (_changes.isEmpty) {
    stdout.writeln('Changed: nothing (already set up).');
  } else {
    stdout.writeln('Changed:');
    for (final c in _changes) {
      stdout.writeln('  + $c');
    }
  }
  if (_unchanged.isNotEmpty) {
    stdout.writeln('Already fine:');
    for (final c in _unchanged) {
      stdout.writeln('  = $c');
    }
  }
  if (_warnings.isNotEmpty) {
    stdout.writeln('Warnings:');
    for (final w in _warnings) {
      stdout.writeln('  ! $w');
    }
  }
  stdout.writeln('');
  stdout.writeln('Next steps:');
  stdout.writeln('  1. flutter pub get');
  stdout.writeln('  2. dart pub global activate flutterfire_cli');
  stdout.writeln('     flutterfire configure     (overwrites lib/firebase_options.dart)');
  stdout.writeln('  3. Firebase Console: enable Authentication > Phone, add a test phone number,');
  stdout.writeln('     create Firestore, then: firebase deploy --only firestore:rules');
  stdout.writeln('  4. Android: add SHA-1 and SHA-256 fingerprints in Project settings, re-run flutterfire configure.');
  stdout.writeln('  5. iOS: in Xcode enable Push Notifications + Background Modes (Remote notifications) for push.');
  stdout.writeln('  6. flutter run          (add --dart-define=USE_LOCAL=true to force the offline demo)');
}

String _eolOf(String s) => s.contains('\r\n') ? '\r\n' : '\n';

// ---------------------------------------------------------------- Android

void _setupGradle() {
  File? file;
  for (final p in <String>['android/app/build.gradle.kts', 'android/app/build.gradle']) {
    final f = File(p);
    if (f.existsSync()) {
      file = f;
      break;
    }
  }
  if (file == null) {
    _warnings.add('No android/app/build.gradle(.kts) found. Set minSdk to 24 manually.');
    return;
  }
  final src = file.readAsStringSync();
  final re = RegExp(r'(?<![\w.])(minSdk(?:Version)?)(\s*=\s*|[ \t]+)(flutter\.minSdkVersion|\d+)');
  var found = false;
  var changed = false;
  final out = src.replaceAllMapped(re, (Match m) {
    found = true;
    final n = int.tryParse(m.group(3)!);
    if (n != null && n >= 24) return m.group(0)!;
    changed = true;
    return '${m.group(1)}${m.group(2)}24';
  });
  if (!found) {
    _warnings.add('Could not find a minSdk setting in ${file.path}. Set minSdk to 24 manually (needed by Firebase).');
    return;
  }
  if (changed) {
    file.writeAsStringSync(out);
    _changes.add('${file.path}: minSdk set to 24');
  } else {
    _unchanged.add('${file.path}: minSdk already >= 24');
  }
}

void _setupManifest() {
  const path = 'android/app/src/main/AndroidManifest.xml';
  final file = File(path);
  if (!file.existsSync()) {
    _warnings.add('$path not found.');
    return;
  }
  var src = file.readAsStringSync();
  final eol = _eolOf(src);
  var changed = false;

  // Permissions, inserted on their own lines before <application.
  const perms = <String>[
    'android.permission.INTERNET',
    'android.permission.ACCESS_COARSE_LOCATION',
    'android.permission.ACCESS_FINE_LOCATION',
    'android.permission.POST_NOTIFICATIONS',
  ];
  final missingPerms = perms.where((p) => !src.contains('"$p"')).toList();
  if (missingPerms.isNotEmpty) {
    final appIdx = src.indexOf('<application');
    if (appIdx < 0) {
      _warnings.add('No <application> element in $path. Add the permissions manually: ${missingPerms.join(', ')}');
    } else {
      final lineStart = src.lastIndexOf('\n', appIdx) + 1;
      final block = missingPerms
          .map((p) => '    <uses-permission android:name="$p"/>$eol')
          .join();
      src = src.substring(0, lineStart) + block + src.substring(lineStart);
      changed = true;
      _changes.add('$path: added ${missingPerms.map((p) => p.split('.').last).join(', ')}');
    }
  } else {
    _unchanged.add('$path: permissions present');
  }

  // <queries> intents for tel: and https: (url_launcher).
  final intents = StringBuffer();
  final added = <String>[];
  for (final scheme in <String>['tel', 'https']) {
    if (!RegExp('android:scheme="$scheme"').hasMatch(src)) {
      intents
        ..write('        <intent>$eol')
        ..write('            <action android:name="android.intent.action.VIEW"/>$eol')
        ..write('            <data android:scheme="$scheme"/>$eol')
        ..write('        </intent>$eol');
      added.add(scheme);
    }
  }
  if (added.isNotEmpty) {
    final qClose = src.indexOf('</queries>');
    if (qClose >= 0) {
      final lineStart = src.lastIndexOf('\n', qClose) + 1;
      src = src.substring(0, lineStart) + intents.toString() + src.substring(lineStart);
      changed = true;
    } else {
      final mClose = src.lastIndexOf('</manifest>');
      if (mClose < 0) {
        _warnings.add('No </manifest> in $path. Add a <queries> block for tel and https manually.');
      } else {
        final lineStart = src.lastIndexOf('\n', mClose) + 1;
        final block = '    <queries>$eol${intents.toString()}    </queries>$eol';
        src = src.substring(0, lineStart) + block + src.substring(lineStart);
        changed = true;
      }
    }
    if (changed) _changes.add('$path: <queries> now allows ${added.join(' and ')} links');
  } else {
    _unchanged.add('$path: <queries> for tel and https present');
  }

  if (changed) file.writeAsStringSync(src);
}

// -------------------------------------------------------------------- iOS

void _setupPlist() {
  const path = 'ios/Runner/Info.plist';
  final file = File(path);
  if (!file.existsSync()) {
    _warnings.add('$path not found.');
    return;
  }
  var src = file.readAsStringSync();
  final eol = _eolOf(src);
  var changed = false;

  if (!src.contains('<key>NSLocationWhenInUseUsageDescription</key>')) {
    final idx = src.lastIndexOf('</dict>');
    if (idx < 0) {
      _warnings.add('Malformed $path (no </dict>). Add NSLocationWhenInUseUsageDescription manually.');
    } else {
      final block = '\t<key>NSLocationWhenInUseUsageDescription</key>$eol'
          '\t<string>BloodLink uses your location to find blood requests near you.</string>$eol';
      src = src.substring(0, idx) + block + src.substring(idx);
      changed = true;
      _changes.add('$path: added NSLocationWhenInUseUsageDescription');
    }
  } else {
    _unchanged.add('$path: location usage description present');
  }

  const key = '<key>LSApplicationQueriesSchemes</key>';
  if (!src.contains(key)) {
    final idx = src.lastIndexOf('</dict>');
    if (idx < 0) {
      _warnings.add('Malformed $path (no </dict>). Add LSApplicationQueriesSchemes manually.');
    } else {
      final block = '\t$key$eol'
          '\t<array>$eol'
          '\t\t<string>tel</string>$eol'
          '\t\t<string>https</string>$eol'
          '\t</array>$eol';
      src = src.substring(0, idx) + block + src.substring(idx);
      changed = true;
      _changes.add('$path: added LSApplicationQueriesSchemes (tel, https)');
    }
  } else {
    // Key exists: make sure tel and https are inside its array.
    final keyIdx = src.indexOf(key);
    final arrEnd = src.indexOf('</array>', keyIdx);
    if (arrEnd < 0) {
      _warnings.add('Could not parse LSApplicationQueriesSchemes in $path. Make sure it lists tel and https.');
    } else {
      final arrayText = src.substring(keyIdx, arrEnd);
      final missing = <String>[
        for (final s in <String>['tel', 'https'])
          if (!arrayText.contains('<string>$s</string>')) s,
      ];
      if (missing.isEmpty) {
        _unchanged.add('$path: LSApplicationQueriesSchemes has tel and https');
      } else {
        final lineStart = src.lastIndexOf('\n', arrEnd) + 1;
        final block = missing.map((s) => '\t\t<string>$s</string>$eol').join();
        src = src.substring(0, lineStart) + block + src.substring(lineStart);
        changed = true;
        _changes.add('$path: LSApplicationQueriesSchemes now includes ${missing.join(' and ')}');
      }
    }
  }

  if (changed) file.writeAsStringSync(src);
}

void _setupPodfile() {
  const path = 'ios/Podfile';
  final file = File(path);
  if (!file.existsSync()) {
    _warnings.add('$path not found (it is created on first iOS build / on macOS). '
        "Re-run this script afterwards to set platform :ios, '15.0'.");
    return;
  }
  final src = file.readAsStringSync();
  final eol = _eolOf(src);
  final re = RegExp(r"^[ \t]*#?[ \t]*platform[ \t]*:ios[ \t]*,[ \t]*'([^']*)'[ \t]*$", multiLine: true);
  final m = re.firstMatch(src);
  if (m == null) {
    file.writeAsStringSync("platform :ios, '15.0'$eol$src");
    _changes.add("$path: added platform :ios, '15.0'");
    return;
  }
  final line = m.group(0)!;
  final isCommented = line.trimLeft().startsWith('#');
  final major = int.tryParse(m.group(1)!.split('.').first) ?? 0;
  if (!isCommented && major >= 15) {
    _unchanged.add("$path: platform :ios already $major");
    return;
  }
  file.writeAsStringSync(src.replaceRange(m.start, m.end, "platform :ios, '15.0'"));
  _changes.add("$path: platform :ios set to '15.0'");
}
