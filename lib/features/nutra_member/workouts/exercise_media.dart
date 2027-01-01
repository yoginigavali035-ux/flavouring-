import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../../core/constants/api_constants.dart';

/// Exercise media resolution shared by the member workout screens.
///
/// Mirrors the web member pages (NutraAssignedExerciseLibrary /
/// NutraAssignedWorkout `getExerciseImage`), so the app shows the same media
/// as the web for every exercise:
///
///   1. the first non-empty of `gifUrl`, `imageUrl`, `gif`, `image`
///   2. otherwise the server's name-based GIF: `/exercise_gifs/<Name>.gif`
///
/// Workout-template routine items usually carry only `id` + `name` and an
/// empty `gifUrl`, so step 2 is what supplies most assigned-exercise media.

const Set<String> _localHosts = {'localhost', '127.0.0.1', '0.0.0.0'};

final RegExp _absoluteUrl = RegExp(
  r'^(https?:)//([^/?#]*)(.*)$',
  caseSensitive: false,
  dotAll: true,
);

String _mediaBase(String? baseUrl) =>
    (baseUrl ?? ApiConstants.imageBaseUrl).trim().replaceAll(RegExp(r'/+$'), '');

String _firstNonEmptyString(Map exercise, List<String> keys) {
  for (final key in keys) {
    final value = exercise[key];
    if (value is String && value.trim().isNotEmpty) return value.trim();
  }
  return '';
}

/// Display name used for the name-based GIF (same field order as the web).
String exerciseDisplayName(Map exercise) =>
    _firstNonEmptyString(exercise, const ['name', 'exerciseName', 'title', 'label']);

/// Resolves a stored media value to a loadable URL.
///
/// * Absolute URLs are returned unchanged (query strings such as signed-URL
///   parameters are preserved byte-for-byte).
/// * Absolute URLs pointing at a local dev host are re-homed onto the media
///   base URL, keeping path, query and fragment (same as web `getFullUrl`).
/// * Relative paths are resolved against the configured media base URL.
String resolveMediaUrl(dynamic src, {String? baseUrl}) {
  if (src is! String) return '';
  final s = src.trim().replaceAll(r'\', '/');
  if (s.isEmpty) return '';

  final base = _mediaBase(baseUrl);
  final match = _absoluteUrl.firstMatch(s);
  if (match != null) {
    final authority = match.group(2)!;
    final hostPort = authority.substring(authority.lastIndexOf('@') + 1);
    final host = hostPort.startsWith('[')
        ? hostPort.substring(0, hostPort.indexOf(']') + 1)
        : hostPort.split(':').first;
    if (_localHosts.contains(host.toLowerCase()) && base.isNotEmpty) {
      return '$base${match.group(3)!}';
    }
    return s;
  }

  return '$base${s.startsWith('/') ? s : '/$s'}';
}

/// Port of the web `getExerciseGif(name)`: "Band Assisted Pull-Up" ->
/// `<base>/exercise_gifs/Band_Assisted_Pull-Up.gif`.
String exerciseGifUrlForName(String name, {String? baseUrl}) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return '';

  String cap(String part) => part.isEmpty
      ? ''
      : '${part[0].toUpperCase()}${part.substring(1).toLowerCase()}';

  final filename = trimmed
      .split(RegExp(r'[\s_]+'))
      .map((word) => word.contains('-')
          ? word.split('-').map(cap).join('-')
          : cap(word))
      .join('_')
      .replaceAll('/', '_');

  return '${_mediaBase(baseUrl)}/exercise_gifs/'
      '${Uri.encodeComponent(filename)}.gif';
}

/// The media URL for an exercise map, or '' when there is nothing to show.
String resolveExerciseMediaUrl(Map exercise, {String? baseUrl}) {
  final embedded = _firstNonEmptyString(
    exercise,
    const ['gifUrl', 'imageUrl', 'gif', 'image'],
  );
  if (embedded.isNotEmpty) return resolveMediaUrl(embedded, baseUrl: baseUrl);
  return exerciseGifUrlForName(exerciseDisplayName(exercise), baseUrl: baseUrl);
}

/// Playback speed for exercise GIFs, relative to the speed encoded in the
/// file. The server's demonstration GIFs flip between the start and end pose
/// every 400 ms, which reads as a rapid flicker on a phone; at 0.4x each pose
/// is held for one second, a calm, normal exercise tempo.
const double kExerciseGifSpeed = 0.4;

/// How long one GIF frame stays on screen.
///
/// Frame delays of 10 ms or less are treated as 100 ms, the same rule web
/// browsers apply (such files otherwise play as a blur), and the result is
/// slowed by [kExerciseGifSpeed].
Duration exerciseFrameHold(Duration encoded) {
  final base = encoded.inMilliseconds <= 10 ? const Duration(milliseconds: 100) : encoded;
  return Duration(microseconds: (base.inMicroseconds / kExerciseGifSpeed).round());
}

/// Loads the encoded bytes of a media URL; replaceable in tests.
typedef ExerciseMediaLoader = Future<Uint8List> Function(String url);

Future<Uint8List> _httpLoad(String url) async {
  final res = await http.get(Uri.parse(url));
  if (res.statusCode != 200 || res.bodyBytes.isEmpty) {
    throw http.ClientException('HTTP ${res.statusCode}', Uri.parse(url));
  }
  return res.bodyBytes;
}

/// Small LRU of downloaded media so list rows do not refetch while scrolling.
class _MediaBytesCache {
  static const int _maxBytes = 40 * 1024 * 1024;
  final Map<String, Future<Uint8List>> _entries = <String, Future<Uint8List>>{};
  final Map<String, int> _sizes = <String, int>{};
  int _total = 0;

  Future<Uint8List> get(String url, ExerciseMediaLoader load) {
    final hit = _entries.remove(url);
    if (hit != null) return _entries[url] = hit; // move to most-recent
    final future = load(url);
    _entries[url] = future;
    future.then((bytes) {
      if (!identical(_entries[url], future)) return;
      _sizes[url] = bytes.length;
      _total += bytes.length;
      while (_total > _maxBytes && _entries.length > 1) {
        final oldest = _entries.keys.first;
        _entries.remove(oldest);
        _total -= _sizes.remove(oldest) ?? 0;
      }
    }, onError: (Object _) {
      // Failures are not cached: the next build retries.
      if (identical(_entries[url], future)) _entries.remove(url);
    });
    return future;
  }

  void clear() {
    _entries.clear();
    _sizes.clear();
    _total = 0;
  }
}

final _MediaBytesCache _bytesCache = _MediaBytesCache();

/// Network exercise media (animated GIF or static image) that fills its box.
///
/// Animated GIFs loop continuously at a normal tempo: each frame is held for
/// [exerciseFrameHold] of its encoded duration. The [placeholder] is shown
/// while loading, when [url] is empty, and when the media fails to load.
class ExerciseMediaImage extends StatefulWidget {
  const ExerciseMediaImage({
    super.key,
    required this.url,
    required this.placeholder,
    this.boxSize,
  });

  final String url;
  final Widget placeholder;

  /// Logical edge length of the (square) box; caps the decode resolution so
  /// large GIFs do not hold full-size frames in memory.
  final double? boxSize;

  /// Byte loader used for every exercise media request (tests swap it).
  static ExerciseMediaLoader loader = _httpLoad;

  /// Drops cached media bytes (tests, memory pressure).
  static void clearCache() => _bytesCache.clear();

  @override
  State<ExerciseMediaImage> createState() => _ExerciseMediaImageState();
}

class _ExerciseMediaImageState extends State<ExerciseMediaImage> {
  ui.Codec? _codec;
  ui.Image? _frame;
  Timer? _timer;
  bool _failed = false;
  bool _active = true;
  int _generation = 0;
  int? _decodePx;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final px = _targetPx();
    final active = TickerMode.valuesOf(context).enabled;
    if (_decodePx == null || px != _decodePx) {
      _decodePx = px;
      _load();
    } else if (active != _active) {
      _active = active;
      if (active) {
        _scheduleNext(Duration.zero);
      } else {
        _timer?.cancel();
      }
      return;
    }
    _active = active;
  }

  @override
  void didUpdateWidget(ExerciseMediaImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url || oldWidget.boxSize != widget.boxSize) {
      _decodePx = _targetPx();
      _load();
    }
  }

  /// 2x the box keeps BoxFit.cover sharp for aspect ratios up to 2:1.
  int _targetPx() {
    final box = widget.boxSize;
    if (box == null || !box.isFinite || box <= 0) return 0;
    return (box * MediaQuery.devicePixelRatioOf(context) * 2).ceil();
  }

  void _reset() {
    _generation++;
    _timer?.cancel();
    _timer = null;
    _codec?.dispose();
    _codec = null;
    _frame?.dispose();
    _frame = null;
    _failed = false;
  }

  Future<void> _load() async {
    _reset();
    final url = widget.url;
    if (url.isEmpty) return;
    final gen = _generation;
    final px = _decodePx ?? 0;
    try {
      final bytes = await _bytesCache.get(url, ExerciseMediaImage.loader);
      if (!mounted || gen != _generation) return;
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      buffer.dispose();
      int? tw;
      int? th;
      if (px > 0 && (descriptor.width > px || descriptor.height > px)) {
        // Fit inside px x px, keeping the aspect ratio.
        if (descriptor.width >= descriptor.height) {
          tw = px;
        } else {
          th = px;
        }
      }
      final codec = await descriptor.instantiateCodec(targetWidth: tw, targetHeight: th);
      descriptor.dispose();
      if (!mounted || gen != _generation) {
        codec.dispose();
        return;
      }
      _codec = codec;
      await _showNextFrame(gen);
    } catch (_) {
      if (!mounted || gen != _generation) return;
      setState(() => _failed = true);
    }
  }

  Future<void> _showNextFrame(int gen) async {
    final codec = _codec;
    if (codec == null) return;
    final ui.FrameInfo info;
    try {
      info = await codec.getNextFrame();
    } catch (_) {
      if (mounted && gen == _generation) setState(() => _failed = true);
      return;
    }
    if (!mounted || gen != _generation) {
      info.image.dispose();
      return;
    }
    final previous = _frame;
    setState(() => _frame = info.image);
    previous?.dispose();
    if (codec.frameCount > 1 && _active) {
      _scheduleNext(exerciseFrameHold(info.duration));
    }
  }

  void _scheduleNext(Duration delay) {
    _timer?.cancel();
    if (_codec == null || _codec!.frameCount <= 1) return;
    final gen = _generation;
    _timer = Timer(delay, () {
      if (mounted && gen == _generation && _active) _showNextFrame(gen);
    });
  }

  @override
  void dispose() {
    _reset();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final frame = _frame;
    if (widget.url.isEmpty || _failed || frame == null) return widget.placeholder;
    return RawImage(
      key: ValueKey<String>(widget.url),
      image: frame,
      fit: BoxFit.cover,
      filterQuality: FilterQuality.medium,
    );
  }
}
