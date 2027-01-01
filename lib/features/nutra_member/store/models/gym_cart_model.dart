class GymCartItem {
  final String productId;
  final String productName;
  final String productCategory;
  final String? image;
  final double price;
  final int quantity;
  final double subtotal;

  GymCartItem({
    required this.productId,
    required this.productName,
    required this.productCategory,
    this.image,
    required this.price,
    required this.quantity,
    required this.subtotal,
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

  factory GymCartItem.fromJson(Map<String, dynamic> json) {
    final prod = json['productId'];
    String pId = '';
    String pName = json['productName']?.toString() ?? 'Product';
    String pCat = json['productCategory']?.toString() ?? 'Category';
    String? pImg;

    if (prod is Map) {
      pId = prod['_id']?.toString() ?? prod['id']?.toString() ?? '';
      pName = prod['name']?.toString() ?? pName;
      pCat = prod['category']?.toString() ?? pCat;
      pImg = prod['image']?.toString() ?? prod['imageUrl']?.toString() ?? prod['thumbnail']?.toString();
      if (pImg == null && prod['media'] is List && (prod['media'] as List).isNotEmpty) {
        final m0 = (prod['media'] as List).first;
        pImg = m0 is String ? m0 : m0['url']?.toString();
      }
    } else {
      pId = prod?.toString() ?? json['id']?.toString() ?? '';
      pImg = json['image']?.toString() ?? json['imageUrl']?.toString();
    }

    pImg = normalizeUrl(pImg);

    final pPrice = double.tryParse(json['price']?.toString() ?? '0') ?? 0;
    final pQty = int.tryParse(json['quantity']?.toString() ?? '1') ?? 1;
    final pSubtotal = double.tryParse(json['subtotal']?.toString() ?? '0') ?? (pPrice * pQty);

    return GymCartItem(
      productId: pId,
      productName: pName,
      productCategory: pCat,
      image: pImg,
      price: pPrice,
      quantity: pQty,
      subtotal: pSubtotal,
    );
  }
}

class GymCart {
  final List<GymCartItem> items;
  final double subtotal;
  final double tax;
  final double total;
  final int itemCount;
  final String? cartId;

  GymCart({
    required this.items,
    required this.subtotal,
    required this.tax,
    required this.total,
    required this.itemCount,
    this.cartId,
  });

  factory GymCart.fromJson(Map<String, dynamic> json) {
    var rawItems = json['items'] as List? ?? [];
    List<GymCartItem> parsedItems = rawItems.map((i) => GymCartItem.fromJson(i as Map<String, dynamic>)).toList();

    double sTotal = double.tryParse(json['subtotal']?.toString() ?? '0') ?? 0;
    if (sTotal == 0) {
      sTotal = parsedItems.fold(0.0, (sum, item) => sum + item.subtotal);
    }
    double tTax = double.tryParse(json['tax']?.toString() ?? '0') ?? (sTotal * 0.18);
    double tTotal = double.tryParse(json['total']?.toString() ?? '0') ?? (sTotal + tTax);

    return GymCart(
      items: parsedItems,
      subtotal: sTotal,
      tax: tTax,
      total: tTotal,
      itemCount: int.tryParse(json['itemCount']?.toString() ?? '${parsedItems.length}') ?? parsedItems.length,
      cartId: json['cartId']?.toString() ?? json['_id']?.toString(),
    );
  }

  factory GymCart.empty() => GymCart(items: [], subtotal: 0, tax: 0, total: 0, itemCount: 0);
}
