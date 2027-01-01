class GymProduct {
  final String id;
  final String name;
  final String category;
  final double price;
  final double? originalPrice;
  final String? image;
  final List<String> media;
  final int quantity;
  final int reorderLevel;
  final bool isActive;
  final double rating;
  final int reviewsCount;
  final String description;
  final String? brand;
  final String? uom;
  final double? weight;

  GymProduct({
    required this.id,
    required this.name,
    required this.category,
    required this.price,
    this.originalPrice,
    this.image,
    required this.media,
    required this.quantity,
    required this.reorderLevel,
    required this.isActive,
    required this.rating,
    required this.reviewsCount,
    required this.description,
    this.brand,
    this.uom,
    this.weight,
  });

  static String? normalizeUrl(String? url) {
    if (url == null || url.trim().isEmpty || url == 'null') return null;
    String clean = url.trim().replaceAll('\\', '/');

    if (clean.contains('localhost:') || clean.contains('127.0.0.1:') || clean.contains('0.0.0.0:')) {
      clean = clean.replaceAll(RegExp(r'http[s]?://(localhost|127\.0\.0\.1|0\.0\.0\.0):\d+'), 'https://api.acczite.in');
    }

    if (clean.startsWith('http://') || clean.startsWith('https://')) {
      return clean;
    }
    if (clean.startsWith('/')) {
      return 'https://api.acczite.in$clean';
    }
    return 'https://api.acczite.in/$clean';
  }

  factory GymProduct.fromJson(Map<String, dynamic> json) {
    double parsedPrice = double.tryParse(json['price']?.toString() ?? '0') ?? 0;
    if (parsedPrice == 0 && json['priceTiers'] is List && (json['priceTiers'] as List).isNotEmpty) {
      parsedPrice = double.tryParse((json['priceTiers'] as List)[0]['price']?.toString() ?? '0') ?? 0;
    }

    double? origPrice;
    if (json['originalPrice'] != null) {
      origPrice = double.tryParse(json['originalPrice'].toString());
    }

    List<String> rawMedia = [];
    if (json['media'] is List) rawMedia.addAll((json['media'] as List).map((e) => e is String ? e : (e is Map ? e['url']?.toString() ?? '' : '')).where((s) => s.isNotEmpty));
    if (json['images'] is List) rawMedia.addAll((json['images'] as List).map((e) => e?.toString() ?? '').where((s) => s.isNotEmpty));
    if (json['photos'] is List) rawMedia.addAll((json['photos'] as List).map((e) => e?.toString() ?? '').where((s) => s.isNotEmpty));

    List<String> parsedMedia = rawMedia.map((u) => normalizeUrl(u)).whereType<String>().toList();

    String? singleImg = normalizeUrl(json['image']?.toString() ?? json['imageUrl']?.toString() ?? json['thumbnail']?.toString() ?? json['photo']?.toString());
    if (singleImg != null && !parsedMedia.contains(singleImg)) {
      parsedMedia.insert(0, singleImg);
    }

    return GymProduct(
      id: json['_id']?.toString() ?? json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Premium Gym Item',
      category: json['category']?.toString() ?? 'Supplements',
      price: parsedPrice,
      originalPrice: origPrice,
      image: singleImg ?? (parsedMedia.isNotEmpty ? parsedMedia.first : null),
      media: parsedMedia,
      quantity: int.tryParse(json['quantity']?.toString() ?? '50') ?? 50,
      reorderLevel: int.tryParse(json['reorderLevel']?.toString() ?? '10') ?? 10,
      isActive: json['isActive'] == null ? true : json['isActive'] == true,
      rating: double.tryParse(json['rating']?.toString() ?? '4.5') ?? 4.5,
      reviewsCount: json['reviews'] is List ? (json['reviews'] as List).length : (int.tryParse(json['reviewsCount']?.toString() ?? '12') ?? 12),
      description: json['description']?.toString() ?? 'High quality product carefully sourced for athletic performance and recovery.',
      brand: json['brand']?.toString(),
      uom: json['uom']?.toString() ?? json['unit']?.toString(),
      weight: json['weight'] != null ? double.tryParse(json['weight'].toString()) : null,
    );
  }

  bool get inStock => isActive && quantity > 0;
  bool get lowStock => quantity <= reorderLevel && quantity > 0;
}
