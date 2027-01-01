// Builds the app for one organization. See README.md.
//
//   dart run tool/brand.dart list
//   dart run tool/brand.dart new <id> "<App Name>" [--package com.x.y]
//   dart run tool/brand.dart prepare [<id>|all]
//   dart run tool/brand.dart run <id> [flutter args]
//   dart run tool/brand.dart apk <id>|all
//   dart run tool/brand.dart aab <id>|all
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:image/image.dart' as img;

final _idPattern = RegExp(r'^[a-z][a-z0-9]{1,29}$');
final _packagePattern = RegExp(r'^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*){2,}$');
const _reservedIds = {'main', 'debug', 'release', 'profile', 'all'};

Never _fail(String message) {
  stderr.writeln('ERROR: $message');
  exit(1);
}

Future<void> main(List<String> args) async {
  if (!File('pubspec.yaml').existsSync() || !Directory('brands').existsSync()) {
    _fail('Run this from the project folder.');
  }
  final command = args.isEmpty ? 'help' : args.first;
  final rest = args.skip(1).toList();
  switch (command) {
    case 'list':
      for (final b in _allBrands()) {
        stdout.writeln('${b.id.padRight(16)} ${b.applicationId.padRight(34)} ${b.appName}');
      }
    case 'new':
      _create(rest);
    case 'prepare':
      _prepare(_select(rest.isEmpty ? 'all' : rest.first));
    case 'run':
      final brand = _select(rest.firstOrNull).single;
      _prepare([brand]);
      await _flutter(['run', ...brand.flutterArgs, ...rest.skip(1)]);
    case 'apk' || 'aab':
      final brands = _select(rest.firstOrNull);
      _prepare(brands);
      if (command == 'aab') {
        for (final b in brands) {
          if (b.keyFile == null) {
            _fail('${b.id} has no upload key, and Google Play refuses a bundle without one.\n'
                'Create android/keys/${b.id}.properties (see android/key.properties.example).');
          }
        }
      }
      for (final b in brands) {
        await _build(b, bundle: command == 'aab', extra: rest.skip(1).toList());
      }
    default:
      stdout.writeln(File('tool/brand.dart')
          .readAsLinesSync()
          .skip(1)
          .takeWhile((l) => l.startsWith('//'))
          .map((l) => l.length > 2 ? l.substring(3) : '')
          .join('\n'));
  }
}

// ── Brands ──────────────────────────────────────────────────────────────────

class _Brand {
  _Brand(this.id, this.json);

  final String id;
  final Map<String, dynamic> json;

  String get dir => 'brands/$id';
  String get definesFile => '$dir/defines.json';
  List<String> get flutterArgs => ['--flavor', id, '--dart-define-from-file=$definesFile'];

  String text(String key) {
    final v = json[key];
    if (v is! String || v.trim().isEmpty) _fail('$dir/brand.json: "$key" is missing.');
    return v.trim();
  }

  String get appName => text('appName');
  String get shortName => text('shortName');
  String get applicationId => text('applicationId');
  List<String> get organizations => [
        for (final o in (json['organizations'] as List? ?? const [])) '$o'.trim().toLowerCase(),
      ];

  int? color(String key) {
    final v = (json['colors'] as Map?)?[key];
    if (v == null) return null;
    final m = RegExp(r'^#([0-9a-fA-F]{6})$').firstMatch('$v');
    if (m == null) _fail('$dir/brand.json: colour "$key" must look like #0B3B5A, not "$v".');
    return int.parse(m.group(1)!, radix: 16);
  }

  int requiredColor(String key) =>
      color(key) ?? _fail('$dir/brand.json: colour "$key" is missing.');

  /// The brand's own upload key, or the shared one.
  File? get keyFile {
    for (final path in ['android/keys/$id.properties', 'android/key.properties']) {
      if (File(path).existsSync()) return File(path);
    }
    return null;
  }

  void validate() {
    if (!_idPattern.hasMatch(id) || id.startsWith('test') || _reservedIds.contains(id)) {
      _fail('"$id" cannot be a brand id. Use 2 to 30 small letters and digits, starting with a '
          'letter, and not starting with "test".');
    }
    if (!_packagePattern.hasMatch(applicationId)) {
      _fail('$dir/brand.json: applicationId "$applicationId" must look like com.company.app.');
    }
    if (applicationId.startsWith('com.example.')) {
      _fail('$dir/brand.json: Google Play refuses com.example packages.');
    }
    if (!RegExp(r'^[A-Za-z0-9]+$').hasMatch(shortName)) {
      _fail('$dir/brand.json: shortName starts file names, so use letters and digits only.');
    }
    if (organizations.any((o) => o.isEmpty || o.contains('|'))) {
      _fail('$dir/brand.json: organizations cannot be blank or contain "|".');
    }
    if (!File('$dir/logo.png').existsSync()) _fail('$dir/logo.png is missing.');
  }
}

List<_Brand> _allBrands() {
  final brands = [
    for (final d in Directory('brands').listSync().whereType<Directory>())
      if (File('${d.path}/brand.json').existsSync())
        _Brand(
          d.uri.pathSegments.lastWhere((s) => s.isNotEmpty),
          _readJson(File('${d.path}/brand.json')),
        ),
  ]..sort((a, b) => a.id.compareTo(b.id));
  final seen = <String, String>{};
  for (final b in brands) {
    final other = seen[b.applicationId];
    if (other != null) _fail('$other and ${b.id} both use the package ${b.applicationId}.');
    seen[b.applicationId] = b.id;
  }
  return brands;
}

Map<String, dynamic> _readJson(File f) {
  try {
    return jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
  } catch (e) {
    _fail('${f.path} is not valid JSON: $e');
  }
}

List<_Brand> _select(String? id) {
  final all = _allBrands();
  if (id == 'all') return all;
  final found = all.where((b) => b.id == id).toList();
  if (found.isEmpty) {
    _fail('Name one of these brands: ${all.map((b) => b.id).join(', ')}.');
  }
  return found;
}

void _create(List<String> args) {
  if (args.length < 2) _fail('Usage: new <id> "<App Name>" [--package com.x.y]');
  final id = args[0], name = args[1];
  final p = args.indexOf('--package');
  if (p != -1 && p + 1 >= args.length) _fail('--package needs a value.');
  final dir = Directory('brands/$id');
  if (dir.existsSync()) _fail('${dir.path} already exists.');
  final short = name.replaceAll(RegExp('[^A-Za-z0-9]'), '');
  final brand = _Brand(id, {
    'appName': name,
    'shortName': short.isEmpty ? id : short,
    'applicationId': p == -1 ? 'com.acczite.$id' : args[p + 1],
    'organizations': <String>[],
    'privacyPolicyUrl': 'https://acczite.in/privacy-policy',
    'accountDeletionUrl': 'https://acczite.in/account-deletion',
    'supportEmail': 'support@bizunite.in',
    'colors': {'primary': '#0B3B5A', 'accent': '#F28C28', 'staff': '#1D6FA5'},
  });
  if (_allBrands().any((b) => b.applicationId == brand.applicationId)) {
    _fail('The package ${brand.applicationId} is already used by another brand.');
  }
  if (!_idPattern.hasMatch(id)) _fail('"$id" cannot be a brand id: use small letters and digits.');
  dir.createSync();
  File('brands/nutraite/logo.png').copySync('${dir.path}/logo.png');
  brand.validate();
  _write('${dir.path}/brand.json', '${const JsonEncoder.withIndent('  ').convert(brand.json)}\n');
  _prepare([brand]);
  stdout.writeln('\nCreated ${dir.path}. Now replace logo.png and edit brand.json.');
}

// ── Generated files ─────────────────────────────────────────────────────────

void _prepare(List<_Brand> brands) {
  for (final b in brands) {
    b.validate();
    final palette = _palette(b);
    _writeDefines(b, palette);
    _writeImages(b);
    _writeAndroidValues(b, palette);
    _warn(b, palette);
    stdout.writeln('Prepared ${b.id} (${b.appName}, ${b.applicationId})');
  }
  _writeSharedLists(_allBrands());
}

void _warn(_Brand b, Map<String, int> palette) {
  void warn(String m) => stdout.writeln('  WARNING ${b.id}: $m');
  if (b.organizations.isEmpty) {
    warn('"organizations" is empty, so accounts of every organization can sign in.');
  }
  if (!File('android/app/src/${b.id}/google-services.json').existsSync()) {
    warn('no android/app/src/${b.id}/google-services.json, so no notifications while closed.');
  }
  for (final key in ['PRIMARY', 'STAFF']) {
    if (_contrastWithWhite(palette[key]!) < 4.5) {
      warn('${key.toLowerCase()} is too light for the white text on it; choose a darker one.');
    }
  }
}

/// Shade name -> (brand.json colour it follows, its value in the original
/// Nutricare palette). Keep in step with BrandHex in lib/core/brand/brand.dart.
const Map<String, (String, int)> _shades = {
  'PRIMARY': ('primary', 0x014024),
  'PRIMARY_SOFT': ('primary', 0x06442F),
  'PRIMARY_MID': ('primary', 0x2E7D4F),
  'PRIMARY_MUTED': ('primary', 0x7CA982),
  'INK': ('primary', 0x102C20),
  'INK_MUTED': ('primary', 0x4B6356),
  'INK_SUBTLE': ('primary', 0x56685E),
  'TINT1': ('primary', 0xE3EFE4),
  'TINT2': ('primary', 0xCCE4D4),
  'TINT3': ('primary', 0xD5E1D7),
  'TINT4': ('primary', 0xE8F0E0),
  'TINT5': ('primary', 0xE7EFE8),
  'TINT6': ('primary', 0xD5E3D7),
  'TINT7': ('primary', 0xD5DFD7),
  'TINT8': ('primary', 0xC8DFCA),
  'TINT9': ('primary', 0xEAF4EA),
  'TINT10': ('primary', 0xDCEEE0),
  'TINT_PALE': ('primary', 0xF3FAF4),
  'TINT_LEAF': ('primary', 0xEDF6E4),
  'TINT_FRESH': ('primary', 0xDCF3E0),
  'TINT_STRONG': ('primary', 0xBFE0C2),
  'ACCENT': ('accent', 0x76BE44),
  'ACCENT_DEEP': ('accent', 0x5C8230),
  'STAFF': ('staff', 0x0D9488),
  'STAFF_DARK': ('staff', 0x065F52),
  'STAFF_DEEP': ('staff', 0x0F766E),
  'STAFF_BRIGHT': ('staff', 0x14B8A6),
  'STAFF_MID': ('staff', 0x009688),
  'STAFF_TINT': ('staff', 0xF0FDFA),
  'STAFF_TINT_STRONG': ('staff', 0xCCFBF1),
  'STAFF_TINT_SOFT': ('staff', 0xDDF3EF),
};
const _originals = {'primary': 0x014024, 'accent': 0x76BE44, 'staff': 0x0D9488};

Map<String, int> _palette(_Brand b) {
  final out = <String, int>{};
  _shades.forEach((name, spec) {
    final (key, original) = spec;
    final chosen = b.requiredColor(key), base = _originals[key]!;
    if (original == base) {
      out[name] = chosen;
    } else if (chosen == base) {
      out[name] = original;
    } else {
      // Same lightness as the original shade, in the brand's hue.
      final c = _toHsl(chosen), from = _toHsl(base), o = _toHsl(original);
      final sat = from.$2 == 0 ? o.$2 : (o.$2 * c.$2 / from.$2).clamp(0.0, 1.0);
      out[name] = _fromHsl(c.$1, sat, o.$3);
    }
  });
  final (h, s, l) = _toHsl(b.requiredColor('primary'));
  out['SPLASH_CENTER'] = b.color('splashCenter') ?? _fromHsl(h, s, math.min(l + 0.12, 0.9));
  out['SPLASH_MID'] = b.color('splashMid') ?? b.requiredColor('primary');
  out['SPLASH_EDGE'] = b.color('splashEdge') ?? _fromHsl(h, s, l * 0.6);
  return out;
}

void _writeDefines(_Brand b, Map<String, int> palette) {
  final background = ['login_bg.png', 'login_bg.jpg']
      .where((f) => File('${b.dir}/$f').existsSync())
      .firstOrNull;
  _write(
    b.definesFile,
    '${const JsonEncoder.withIndent('  ').convert({
          'BRAND_ID': b.id,
          'BRAND_APPLICATION_ID': b.applicationId,
          'BRAND_APP_NAME': b.appName,
          'BRAND_SHORT_NAME': b.shortName,
          'BRAND_ORGANIZATIONS': b.organizations.join('|'),
          'BRAND_PRIVACY_URL': b.text('privacyPolicyUrl'),
          'BRAND_DELETION_URL': b.text('accountDeletionUrl'),
          'BRAND_SUPPORT_EMAIL': b.text('supportEmail'),
          'BRAND_LOGIN_BACKGROUND':
              background == null ? 'assets/images/bg.png' : '${b.dir}/assets/$background',
          'BRAND_PRIMARY_CSS': _css(palette['PRIMARY']!),
          for (final e in palette.entries) 'BRAND_C_${e.key}': '${0xFF000000 | e.value}',
        })}\n',
  );
}

img.Image _png(String path) {
  final image = img.decodePng(File(path).readAsBytesSync());
  if (image == null) _fail('$path is not a PNG image.');
  return image.convert(format: img.Format.uint8, numChannels: 4);
}

img.Image _canvas(int size, [int? background]) {
  final c = img.Image(width: size, height: size, numChannels: 4);
  if (background != null) {
    img.fill(c, color: img.ColorRgba8(background >> 16, (background >> 8) & 255, background & 255, 255));
  }
  return c;
}

/// Draws [art] centred on [canvas], fitted into a square of [box] pixels.
img.Image _place(img.Image canvas, img.Image art, double box) {
  final scale = box / math.max(art.width, art.height);
  final resized = img.copyResize(
    art,
    width: math.max(1, (art.width * scale).round()),
    height: math.max(1, (art.height * scale).round()),
    interpolation: scale < 1 ? img.Interpolation.average : img.Interpolation.cubic,
  );
  return img.compositeImage(canvas, resized, center: true);
}

void _writeImages(_Brand b) {
  final assets = '${b.dir}/assets', res = 'android/app/src/${b.id}/res';
  final logo = _png('${b.dir}/logo.png');
  _copy('${b.dir}/logo.png', '$assets/logo.png');
  _copy(
    File('${b.dir}/logo_full.png').existsSync() ? '${b.dir}/logo_full.png' : '${b.dir}/logo.png',
    '$assets/logo_full.png',
  );
  for (final f in ['login_bg.png', 'login_bg.jpg']) {
    if (File('${b.dir}/$f').existsSync()) {
      _copy('${b.dir}/$f', '$assets/$f');
    } else if (File('$assets/$f').existsSync()) {
      File('$assets/$f').deleteSync();
    }
  }

  // Splash badge: the one supplied, or the logo on a white disc.
  final img.Image splash;
  if (File('${b.dir}/splash.png').existsSync()) {
    splash = _png('${b.dir}/splash.png');
    if (splash.width != splash.height) _fail('${b.dir}/splash.png must be square.');
  } else {
    final disc = img.fillCircle(
      _canvas(720),
      x: 360, y: 360, radius: 358,
      color: img.ColorRgba8(255, 255, 255, 255),
      antialias: true,
    );
    splash = _place(disc, logo, 430);
  }
  final badge = _place(_canvas(720), splash, 720);
  _writePng('$assets/splash.png', badge);
  _writePng('$res/drawable-xxhdpi/splash_badge.png', badge);
  // Android 12+ shows only the middle two thirds of this one.
  _writePng('$res/drawable-xxhdpi/splash_icon_v31.png', _place(_canvas(864), splash, 576));

  // Launcher icon: the one supplied, or the logo with a margin.
  final back = b.color('iconBackground') ?? 0xFFFFFF;
  final img.Image icon;
  if (File('${b.dir}/icon.png').existsSync()) {
    icon = _png('${b.dir}/icon.png');
    if (icon.width != icon.height) _fail('${b.dir}/icon.png must be square.');
  } else {
    icon = _place(_canvas(1024, back), logo, 660);
  }
  const densities = {'mdpi': 1.0, 'hdpi': 1.5, 'xhdpi': 2.0, 'xxhdpi': 3.0, 'xxxhdpi': 4.0};
  densities.forEach((name, d) {
    final size = (48 * d).round(), layer = (108 * d).round();
    _writePng('$res/mipmap-$name/ic_launcher.png', _place(_canvas(size, back), icon, size.toDouble()));
    // Phones cut the layer down to its middle 72dp.
    _writePng(
      '$res/mipmap-$name/ic_launcher_foreground.png',
      _place(_canvas(layer), icon, 72 * d),
    );
  });
  _writePng('${b.dir}/play/app-icon-512.png', _place(_canvas(512, back), icon, 512));
}

void _writeAndroidValues(_Brand b, Map<String, int> palette) {
  String xml(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll(r'\', r'\\')
      .replaceAll("'", r"\'")
      .replaceAll('"', r'\"');
  _write('android/app/src/${b.id}/res/values/brand.xml', '''
<?xml version="1.0" encoding="utf-8"?>
<!-- Made by tool/brand.dart from brands/${b.id}/brand.json. Do not edit. -->
<resources>
    <string name="app_name">${xml(b.appName)}</string>
    <string name="privacy_policy_url" translatable="false">${xml(b.text('privacyPolicyUrl'))}</string>
    <string name="support_email" translatable="false">${xml(b.text('supportEmail'))}</string>
    <color name="brand_primary">${_css(palette['PRIMARY']!)}</color>
    <color name="splash_center">${_css(palette['SPLASH_CENTER']!)}</color>
    <color name="splash_background">${_css(palette['SPLASH_MID']!)}</color>
    <color name="splash_edge">${_css(palette['SPLASH_EDGE']!)}</color>
    <color name="ic_launcher_background">${_css(b.color('iconBackground') ?? 0xFFFFFF)}</color>
    <color name="notification_accent">${_css(palette['PRIMARY']!)}</color>
</resources>
''');
}

/// The asset list in pubspec.yaml and the editor's run menu.
void _writeSharedLists(List<_Brand> brands) {
  final pubspec = File('pubspec.yaml');
  final text = pubspec.readAsStringSync().replaceAll('\r\n', '\n');
  final block = RegExp(r'( *# BRANDS START[^\n]*\n).*?( *# BRANDS END)', dotAll: true);
  if (!block.hasMatch(text)) _fail('pubspec.yaml has lost its "# BRANDS START" / "# BRANDS END" lines.');
  _write(
    'pubspec.yaml',
    text.replaceFirstMapped(
      block,
      (m) => '${m[1]}${[
        for (final b in brands) '    - path: ${b.dir}/assets/\n      flavors:\n        - ${b.id}\n',
      ].join()}${m[2]}',
    ),
  );
  _write(
    '.vscode/launch.json',
    '${const JsonEncoder.withIndent('  ').convert({
          'version': '0.2.0',
          'configurations': [
            for (final b in brands)
              {
                'name': b.appName,
                'request': 'launch',
                'type': 'dart',
                'program': 'lib/main.dart',
                'args': b.flutterArgs,
              },
          ],
        })}\n',
  );
}

// ── Building ────────────────────────────────────────────────────────────────

Future<void> _build(_Brand b, {required bool bundle, required List<String> extra}) async {
  await _flutter(['build', bundle ? 'appbundle' : 'apk', '--release', ...b.flutterArgs, ...extra]);
  final built = File(bundle
      ? 'build/app/outputs/bundle/${b.id}Release/app-${b.id}-release.aab'
      : 'build/app/outputs/flutter-apk/app-${b.id}-release.apk');
  if (!built.existsSync()) _fail('Flutter finished but ${built.path} is not there.');
  _checkFreshCode(b);
  final version = RegExp(r'^version:\s*(\S+)', multiLine: true)
      .firstMatch(File('pubspec.yaml').readAsStringSync())!
      .group(1)!;
  final target = 'dist/${b.id}/${b.shortName}-$version.${bundle ? 'aab' : 'apk'}';
  _copy(built.path, target);
  stdout.writeln('\n${b.appName}: $target');
  if (b.keyFile == null) {
    stdout.writeln('  Signed with the DEBUG key: for testing only, not for Google Play.');
  }
}

/// Stops if Gradle packed Dart code left over from an earlier build.
void _checkFreshCode(_Brand b) {
  final variant = '${b.id}Release', name = '${variant[0].toUpperCase()}${variant.substring(1)}';
  final compiled = Directory('build/app/intermediates/flutter/$variant/jniLibs');
  final packed = 'build/app/intermediates/merged_native_libs/$variant/merge${name}NativeLibs/out/lib';
  final libs = compiled.existsSync()
      ? compiled.listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('libapp.so')).toList()
      : <File>[];
  if (libs.isEmpty) _fail('No compiled app code found in ${compiled.path}.');
  for (final lib in libs) {
    final abi = lib.parent.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
    final other = File('$packed/$abi/libapp.so');
    if (!other.existsSync() || !_sameBytes(lib.readAsBytesSync(), other.readAsBytesSync())) {
      _fail('The $abi code in this ${b.id} build is out of date. '
          'Run "flutter clean", then build again.');
    }
  }
}

bool _sameBytes(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

Future<void> _flutter(List<String> args) async {
  final process = await Process.start(
    'flutter', args,
    mode: ProcessStartMode.inheritStdio,
    runInShell: true,
  );
  final code = await process.exitCode;
  if (code != 0) exit(code);
}

// ── Small helpers ───────────────────────────────────────────────────────────

/// Writes only when something changed, so builds stay incremental.
void _writeBytes(String path, List<int> bytes) {
  final f = File(path);
  if (f.existsSync()) {
    final old = f.readAsBytesSync();
    if (old.length == bytes.length && base64.encode(old) == base64.encode(bytes)) return;
  }
  f.parent.createSync(recursive: true);
  f.writeAsBytesSync(bytes);
}

void _write(String path, String text) => _writeBytes(path, utf8.encode(text));
void _copy(String from, String to) => _writeBytes(to, File(from).readAsBytesSync());
void _writePng(String path, img.Image image) => _writeBytes(path, img.encodePng(image));

String _css(int rgb) => '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';

double _contrastWithWhite(int rgb) {
  double part(int v) {
    final c = v / 255;
    return c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  }

  final l = 0.2126 * part(rgb >> 16) + 0.7152 * part((rgb >> 8) & 255) + 0.0722 * part(rgb & 255);
  return 1.05 / (l + 0.05);
}

(double, double, double) _toHsl(int rgb) {
  final r = (rgb >> 16) / 255, g = ((rgb >> 8) & 255) / 255, b = (rgb & 255) / 255;
  final hi = math.max(r, math.max(g, b)), lo = math.min(r, math.min(g, b));
  final l = (hi + lo) / 2, d = hi - lo;
  if (d == 0) return (0, 0, l);
  final s = d / (1 - (2 * l - 1).abs());
  final h = hi == r ? ((g - b) / d) % 6 : (hi == g ? (b - r) / d + 2 : (r - g) / d + 4);
  return (h * 60, s, l);
}

int _fromHsl(double h, double s, double l) {
  final c = (1 - (2 * l - 1).abs()) * s, x = c * (1 - ((h / 60) % 2 - 1).abs()), m = l - c / 2;
  final (r, g, b) = switch (h ~/ 60) {
    0 => (c, x, 0.0),
    1 => (x, c, 0.0),
    2 => (0.0, c, x),
    3 => (0.0, x, c),
    4 => (x, 0.0, c),
    _ => (c, 0.0, x),
  };
  int v(double n) => ((n + m) * 255).round().clamp(0, 255);
  return v(r) << 16 | v(g) << 8 | v(b);
}
