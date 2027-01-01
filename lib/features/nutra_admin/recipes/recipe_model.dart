// Recipe data models, macro formatting, and video URL parser/validator.

enum RecipeVideoType {
  none,
  youtube,
  directVideo,
  externalWeb,
  invalid,
}

class ParsedRecipeVideo {
  const ParsedRecipeVideo({
    required this.type,
    required this.rawUrl,
    this.uri,
    this.youtubeId,
    this.isYoutubeShort = false,
    this.errorMessage,
  });

  final RecipeVideoType type;
  final String rawUrl;
  final Uri? uri;
  final String? youtubeId;
  final bool isYoutubeShort;
  final String? errorMessage;

  bool get isPlayable =>
      type == RecipeVideoType.youtube ||
      type == RecipeVideoType.directVideo ||
      type == RecipeVideoType.externalWeb;

  String? get thumbnailUrl {
    if (type == RecipeVideoType.youtube &&
        youtubeId != null &&
        youtubeId!.isNotEmpty) {
      return 'https://img.youtube.com/vi/$youtubeId/hqdefault.jpg';
    }
    return null;
  }

  String get typeBadgeLabel {
    switch (type) {
      case RecipeVideoType.youtube:
        return isYoutubeShort ? 'YouTube Shorts' : 'YouTube Video';
      case RecipeVideoType.directVideo:
        return 'Direct Video';
      case RecipeVideoType.externalWeb:
        return 'Video Guide';
      case RecipeVideoType.invalid:
        return 'Invalid Link';
      case RecipeVideoType.none:
        return 'No Video';
    }
  }
}

/// Parses and validates a recipe video URL, supporting:
/// - YouTube watch (`youtube.com/watch?v=...`), short links (`youtu.be/...`),
///   Shorts (`youtube.com/shorts/...`), `/embed/...`, and `/live/...`
/// - Direct video streams (`.mp4`, `.m3u8`, `.webm`, `.mov`, `.mkv`, `.ogg`)
/// - Other valid HTTP(S) web / Drive links as external video guides.
ParsedRecipeVideo parseRecipeVideoUrl(String? raw) {
  final trimmed = (raw ?? '').trim();
  if (trimmed.isEmpty) {
    return const ParsedRecipeVideo(type: RecipeVideoType.none, rawUrl: '');
  }

  final uri = Uri.tryParse(trimmed);
  if (uri == null ||
      (uri.scheme != 'https' && uri.scheme != 'http') ||
      uri.host.isEmpty) {
    return ParsedRecipeVideo(
      type: RecipeVideoType.invalid,
      rawUrl: trimmed,
      errorMessage: 'Please enter a valid http:// or https:// video URL.',
    );
  }

  final ytId = extractYoutubeVideoId(uri);
  if (ytId != null) {
    final isShort = uri.pathSegments.any((s) => s.toLowerCase() == 'shorts');
    return ParsedRecipeVideo(
      type: RecipeVideoType.youtube,
      rawUrl: trimmed,
      uri: uri,
      youtubeId: ytId,
      isYoutubeShort: isShort,
    );
  }

  // If URL looks like youtube.com / youtu.be but had no valid video ID:
  final hostLower = uri.host.toLowerCase();
  if (hostLower.contains('youtube.com') || hostLower == 'youtu.be') {
    return ParsedRecipeVideo(
      type: RecipeVideoType.invalid,
      rawUrl: trimmed,
      uri: uri,
      errorMessage: 'Could not extract a valid YouTube video ID from this link.',
    );
  }

  final pathLower = uri.path.toLowerCase();
  const videoExtensions = <String>[
    '.mp4',
    '.m3u8',
    '.webm',
    '.mov',
    '.mkv',
    '.ogg',
  ];
  if (videoExtensions.any(pathLower.endsWith)) {
    return ParsedRecipeVideo(
      type: RecipeVideoType.directVideo,
      rawUrl: trimmed,
      uri: uri,
    );
  }

  return ParsedRecipeVideo(
    type: RecipeVideoType.externalWeb,
    rawUrl: trimmed,
    uri: uri,
  );
}

/// Extracts a valid YouTube video ID from standard watch, youtu.be, shorts, embed, or live URLs.
String? extractYoutubeVideoId(Uri uri) {
  final host = uri.host.toLowerCase();
  final validIdPattern = RegExp(r'^[A-Za-z0-9_-]{11}$');

  String? candidate;
  if (host == 'youtu.be' || host.endsWith('.youtu.be')) {
    if (uri.pathSegments.isNotEmpty) {
      candidate = uri.pathSegments.first;
    }
  } else if (host == 'youtube.com' ||
      host.endsWith('.youtube.com') ||
      host == 'youtube-nocookie.com' ||
      host.endsWith('.youtube-nocookie.com')) {
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments.isEmpty || segments.first == 'watch') {
      candidate = uri.queryParameters['v'];
    } else if (const {'shorts', 'embed', 'live', 'v'}.contains(segments.first) &&
        segments.length >= 2) {
      candidate = segments[1];
    } else if (uri.queryParameters.containsKey('v')) {
      candidate = uri.queryParameters['v'];
    }
  }

  if (candidate == null) return null;
  final cleaned = candidate.trim();
  if (validIdPattern.hasMatch(cleaned)) {
    return cleaned;
  }
  return null;
}

class RecipeIngredient {
  const RecipeIngredient({required this.name, required this.amount});

  final String name;
  final String amount;

  factory RecipeIngredient.fromJson(dynamic json) {
    if (json is Map) {
      return RecipeIngredient(
        name: (json['name'] ?? '').toString().trim(),
        amount: (json['amount'] ?? '').toString().trim(),
      );
    }
    return RecipeIngredient(name: json?.toString().trim() ?? '', amount: '');
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'name': name.trim(),
    'amount': amount.trim(),
  };
}

class RecipeStep {
  const RecipeStep({required this.description});

  final String description;

  factory RecipeStep.fromJson(dynamic json) {
    if (json is Map) {
      return RecipeStep(
        description: (json['description'] ?? json['step'] ?? '').toString().trim(),
      );
    }
    return RecipeStep(description: json?.toString().trim() ?? '');
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'description': description.trim(),
  };
}

class RecipeModel {
  const RecipeModel({
    required this.id,
    required this.title,
    required this.description,
    required this.videoUrl,
    required this.calories,
    required this.protein,
    required this.carbs,
    required this.fat,
    required this.visibility,
    required this.tags,
    required this.ingredients,
    required this.steps,
    this.category,
    this.imageUrl,
  });

  final String id;
  final String title;
  final String description;
  final String videoUrl;
  final double calories;
  final double protein;
  final double carbs;
  final double fat;
  final String visibility;
  final List<String> tags;
  final List<RecipeIngredient> ingredients;
  final List<RecipeStep> steps;
  final String? category;
  final String? imageUrl;

  bool get isAssignedOnly => visibility == 'assigned';
  bool get hasVideo => videoUrl.trim().isNotEmpty;
  ParsedRecipeVideo get parsedVideo => parseRecipeVideoUrl(videoUrl);

  /// Uses explicit backend image URL if provided, otherwise falls back dynamically
  /// to a YouTube video's thumbnail when the stored video URL is a YouTube link.
  String? get displayImageUrl {
    final explicit = (imageUrl ?? '').trim();
    if (explicit.startsWith('http://') || explicit.startsWith('https://')) {
      return explicit;
    }
    return parsedVideo.thumbnailUrl;
  }

  String get formattedCalories => formatMacroValue(calories);
  String get formattedProtein => formatMacroValue(protein);
  String get formattedCarbs => formatMacroValue(carbs);
  String get formattedFat => formatMacroValue(fat);

  factory RecipeModel.fromJson(Map<String, dynamic> json) {
    final rawTags = json['tags'];
    final tags = rawTags is List
        ? rawTags
              .map((t) => t?.toString().trim() ?? '')
              .where((t) => t.isNotEmpty)
              .toList(growable: false)
        : const <String>[];

    final rawIngs = json['ingredients'];
    final ingredients = rawIngs is List
        ? rawIngs
              .map(RecipeIngredient.fromJson)
              .where((i) => i.name.isNotEmpty)
              .toList(growable: false)
        : const <RecipeIngredient>[];

    final rawSteps = json['steps'];
    final steps = rawSteps is List
        ? rawSteps
              .map(RecipeStep.fromJson)
              .where((s) => s.description.isNotEmpty)
              .toList(growable: false)
        : const <RecipeStep>[];

    final rawVis = (json['visibility'] ?? 'public').toString().trim().toLowerCase();
    final visibility = rawVis == 'assigned' ? 'assigned' : 'public';

    final rawCat = (json['category'] ?? json['mealCategory'] ?? json['mealType'] ?? '')
        .toString()
        .trim();

    final rawImage = (json['imageUrl'] ?? json['image'] ?? json['thumbnailUrl'] ?? '')
        .toString()
        .trim();

    return RecipeModel(
      id: (json['id'] ?? json['_id'] ?? '').toString().trim(),
      title: (json['title'] ?? '').toString().trim(),
      description: (json['description'] ?? '').toString().trim(),
      videoUrl: (json['videoUrl'] ?? '').toString().trim(),
      calories: _parseNum(json['calories']),
      protein: _parseNum(json['protein']),
      carbs: _parseNum(json['carbs']),
      fat: _parseNum(json['fat']),
      visibility: visibility,
      tags: tags,
      ingredients: ingredients,
      steps: steps,
      category: rawCat.isEmpty ? null : rawCat,
      imageUrl: rawImage.isEmpty ? null : rawImage,
    );
  }

  /// Matches the exact payload expected by `/api/nutra/admin/recipes`.
  Map<String, dynamic> toApiPayload() => <String, dynamic>{
    'title': title.trim(),
    'videoUrl': videoUrl.trim(),
    'description': description.trim(),
    'calories': _numOrInt(calories),
    'protein': _numOrInt(protein),
    'carbs': _numOrInt(carbs),
    'fat': _numOrInt(fat),
    'tags': tags,
    'visibility': visibility,
    'ingredients': ingredients.map((i) => i.toJson()).toList(growable: false),
    'steps': steps.map((s) => s.toJson()).toList(growable: false),
  };

  /// Matches search queries across title, tags, description, and category.
  bool matchesSearch(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    if (title.toLowerCase().contains(q)) return true;
    if (description.toLowerCase().contains(q)) return true;
    if ((category ?? '').toLowerCase().contains(q)) return true;
    return tags.any((tag) => tag.toLowerCase().contains(q));
  }
}

String formatMacroValue(double value) {
  if (value.isNaN || value.isInfinite) return '0';
  final rounded = (value * 10).round() / 10;
  if (rounded == rounded.roundToDouble()) {
    return rounded.toInt().toString();
  }
  return rounded.toStringAsFixed(1);
}

double _parseNum(dynamic value) {
  if (value is int) return value.toDouble();
  if (value is double) return value;
  if (value is String) return double.tryParse(value.trim()) ?? 0;
  return 0;
}

num _numOrInt(double value) {
  if (value == value.roundToDouble()) return value.round();
  return double.parse(value.toStringAsFixed(1));
}
