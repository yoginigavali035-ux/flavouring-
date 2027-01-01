import 'gym_cart_model.dart';

class ShippingAddress {
  final String fullName;
  final String phone;
  final String address;
  final String city;
  final String state;
  final String postalCode;

  ShippingAddress({
    required this.fullName,
    required this.phone,
    required this.address,
    required this.city,
    required this.state,
    required this.postalCode,
  });

  factory ShippingAddress.fromJson(Map<String, dynamic> json) {
    return ShippingAddress(
      fullName: json['fullName']?.toString() ?? 'Member Name',
      phone: json['phone']?.toString() ?? '9999999999',
      address: json['address']?.toString() ?? 'Gym Member Address',
      city: json['city']?.toString() ?? 'City',
      state: json['state']?.toString() ?? 'State',
      postalCode: json['postalCode']?.toString() ?? '000000',
    );
  }
}

class GymOrder {
  final String id;
  final String orderNumber;
  final String orderStatus; // placed, approved, processing, shipped, delivered, completed, cancelled, rejected
  final String paymentMethod; // cash, card, upi
  final String paymentStatus; // completed, refunded, pending
  final double total;
  final double subtotal;
  final double tax;
  final double taxPercentage;
  final DateTime createdAt;
  final List<GymCartItem> items;
  final ShippingAddress? shippingAddress;
  final String? notes;

  GymOrder({
    required this.id,
    required this.orderNumber,
    required this.orderStatus,
    required this.paymentMethod,
    required this.paymentStatus,
    required this.total,
    required this.subtotal,
    required this.tax,
    required this.taxPercentage,
    required this.createdAt,
    required this.items,
    this.shippingAddress,
    this.notes,
  });

  factory GymOrder.fromJson(Map<String, dynamic> json) {
    var rawItems = json['items'] as List? ?? [];
    List<GymCartItem> parsedItems = rawItems.map((i) => GymCartItem.fromJson(i as Map<String, dynamic>)).toList();

    return GymOrder(
      id: json['_id']?.toString() ?? json['id']?.toString() ?? '',
      orderNumber: json['orderNumber']?.toString() ?? json['_id']?.toString().substring(0, 8).toUpperCase() ?? 'ORD123',
      orderStatus: json['orderStatus']?.toString().toLowerCase() ?? 'placed',
      paymentMethod: json['paymentMethod']?.toString().toLowerCase() ?? 'cash',
      paymentStatus: json['paymentStatus']?.toString().toLowerCase() ?? 'pending',
      total: double.tryParse(json['total']?.toString() ?? '0') ?? 0,
      subtotal: double.tryParse(json['subtotal']?.toString() ?? '0') ?? 0,
      tax: double.tryParse(json['tax']?.toString() ?? '0') ?? 0,
      taxPercentage: double.tryParse(json['taxPercentage']?.toString() ?? '18') ?? 18,
      createdAt: json['createdAt'] != null ? DateTime.tryParse(json['createdAt'].toString()) ?? DateTime.now() : DateTime.now(),
      items: parsedItems,
      shippingAddress: json['shippingAddress'] != null ? ShippingAddress.fromJson(json['shippingAddress']) : null,
      notes: json['notes']?.toString(),
    );
  }

  bool get isDirectSale => notes?.toLowerCase().contains('direct sale') == true || (shippingAddress?.address.isEmpty == true && shippingAddress?.city.isEmpty == true);
  bool get isCancelled => orderStatus == 'cancelled' || orderStatus == 'rejected';
}
