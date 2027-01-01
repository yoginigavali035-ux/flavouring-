import '../../../../core/constants/api_constants.dart';

class MarketingHelper {
  static String getFullUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    if (trimmed.startsWith('/')) return '${ApiConstants.imageBaseUrl}$trimmed';
    return '${ApiConstants.imageBaseUrl}/$trimmed';
  }
}

class TransformationModel {
  final String id;
  final String memberName;
  final String description;
  final String weightLoss;
  final String duration;
  final String beforeImageUrl;
  final String afterImageUrl;
  final DateTime? createdAt;

  TransformationModel({
    required this.id,
    required this.memberName,
    required this.description,
    required this.weightLoss,
    required this.duration,
    required this.beforeImageUrl,
    required this.afterImageUrl,
    this.createdAt,
  });

  factory TransformationModel.fromJson(Map<String, dynamic> json) {
    return TransformationModel(
      id: json['_id']?.toString() ?? json['id']?.toString() ?? '',
      memberName: json['memberName']?.toString() ?? 'Inspired Member',
      description: json['description']?.toString() ?? '',
      weightLoss: json['weightLoss']?.toString() ?? 'Milestone Achieved',
      duration: json['duration']?.toString() ?? '12 Weeks',
      beforeImageUrl: MarketingHelper.getFullUrl(
        json['beforeImageUrl']?.toString() ??
            json['beforeImage']?.toString() ??
            '',
      ),
      afterImageUrl: MarketingHelper.getFullUrl(
        json['afterImageUrl']?.toString() ??
            json['afterImage']?.toString() ??
            '',
      ),
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())
          : null,
    );
  }
}

class BannerModel {
  final String id;
  final String title;
  final String description;
  final String imageUrl;
  final String linkUrl;

  BannerModel({
    this.id = '',
    required this.title,
    required this.description,
    required this.imageUrl,
    this.linkUrl = '',
  });

  factory BannerModel.fromJson(Map<String, dynamic> json) {
    return BannerModel(
      id: json['_id']?.toString() ?? json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Clinic Spotlight',
      description: json['description']?.toString() ?? '',
      imageUrl: MarketingHelper.getFullUrl(
        json['imageUrl']?.toString() ?? json['image']?.toString() ?? '',
      ),
      linkUrl: json['linkUrl']?.toString() ?? '',
    );
  }
}

class OfferModel {
  final String id;
  final String title;
  final String description;
  final String discountType;
  final String discountValue;
  final String code;

  OfferModel({
    required this.id,
    required this.title,
    required this.description,
    required this.discountType,
    required this.discountValue,
    required this.code,
  });

  factory OfferModel.fromJson(Map<String, dynamic> json) {
    return OfferModel(
      id: json['_id']?.toString() ?? json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Exclusive Offer',
      description: json['description']?.toString() ?? '',
      discountType: json['discountType']?.toString() ?? 'Percentage',
      discountValue: json['discountValue']?.toString() ?? '',
      code: json['code']?.toString() ?? '',
    );
  }
}

class TestimonialModel {
  final String id;
  final String memberName;
  final String text;
  final int rating;
  final String imageUrl;

  TestimonialModel({
    required this.id,
    required this.memberName,
    required this.text,
    required this.rating,
    required this.imageUrl,
  });

  factory TestimonialModel.fromJson(Map<String, dynamic> json) {
    final rawRating = json['rating'];
    final int parsedRating = rawRating is num
        ? rawRating.round()
        : int.tryParse(rawRating?.toString() ?? '') ??
            double.tryParse(rawRating?.toString() ?? '')?.round() ??
            5;
    return TestimonialModel(
      id: json['_id']?.toString() ?? json['id']?.toString() ?? '',
      memberName: json['memberName']?.toString() ?? 'Valued Member',
      text: json['text']?.toString() ?? json['content']?.toString() ?? '',
      rating: parsedRating,
      imageUrl: MarketingHelper.getFullUrl(
        json['imageUrl']?.toString() ??
            json['image']?.toString() ??
            json['avatarUrl']?.toString() ??
            '',
      ),
    );
  }
}

class SocialLinkModel {
  final String id;
  final String platform;
  final String url;

  SocialLinkModel({
    required this.id,
    required this.platform,
    required this.url,
  });

  factory SocialLinkModel.fromJson(Map<String, dynamic> json) {
    return SocialLinkModel(
      id: json['_id']?.toString() ?? json['id']?.toString() ?? '',
      platform: json['platform']?.toString() ?? 'Social',
      url: json['url']?.toString() ?? '',
    );
  }
}
