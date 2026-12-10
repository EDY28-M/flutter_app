import 'package:flutter/foundation.dart';

double _number(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse('${value ?? ''}') ?? 0;
}

double? _optionalNumber(dynamic value) {
  if (value == null) return null;
  final parsed = value is num ? value.toDouble() : double.tryParse('$value');
  return parsed != null && parsed.isFinite ? parsed : null;
}

String? _text(dynamic value) {
  final text = value?.toString().trim();
  return text == null || text.isEmpty ? null : text;
}

Map<String, dynamic> _map(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : const <String, dynamic>{};

DateTime? _date(dynamic value) =>
    value == null ? null : DateTime.tryParse('$value')?.toLocal();

/// A WGS84 coordinate pair from the backend (`latitude`/`longitude`).
@immutable
class RiderPoint {
  const RiderPoint(this.lat, this.lng);

  final double lat;
  final double lng;

  static RiderPoint? fromAddress(Map<String, dynamic> address) {
    final lat = _optionalNumber(address['latitude']);
    final lng = _optionalNumber(address['longitude']);
    if (lat == null || lng == null || lat.abs() > 90 || lng.abs() > 180) {
      return null;
    }
    return RiderPoint(lat, lng);
  }

  Map<String, double> toJson() => {'lat': lat, 'lng': lng};
}

/// The rider's own profile and today's numbers (`GET /rider/me`).
@immutable
class RiderProfile {
  const RiderProfile({
    required this.userId,
    required this.firstName,
    this.lastName,
    this.email,
    this.phone,
    this.photoUrl,
    required this.vehicleType,
    this.vehiclePlate,
    this.ratingAvg,
    required this.totalDeliveries,
    required this.isOnline,
    required this.isAvailable,
    required this.todayDeliveries,
    required this.todayFees,
    required this.todayTips,
  });

  factory RiderProfile.fromJson(Map<String, dynamic> json) {
    final today = _map(json['today']);
    return RiderProfile(
      userId: '${json['user_id'] ?? ''}',
      firstName: _text(json['first_name']) ?? 'Repartidor',
      lastName: _text(json['last_name']),
      email: _text(json['email']),
      phone: _text(json['phone_e164']),
      photoUrl: _text(json['photo_url']),
      vehicleType: _text(json['vehicle_type']) ?? 'moto',
      vehiclePlate: _text(json['vehicle_plate']),
      ratingAvg: _optionalNumber(json['rating_avg']),
      totalDeliveries: _number(json['total_deliveries']).round(),
      isOnline: json['is_online'] == true,
      isAvailable: json['is_available'] == true,
      todayDeliveries: _number(today['deliveries']).round(),
      todayFees: _number(today['delivery_fees_amount']),
      todayTips: _number(today['tips_amount']),
    );
  }

  final String userId;
  final String firstName;
  final String? lastName;
  final String? email;
  final String? phone;
  final String? photoUrl;
  final String vehicleType;
  final String? vehiclePlate;
  final double? ratingAvg;
  final int totalDeliveries;
  final bool isOnline;
  final bool isAvailable;
  final int todayDeliveries;
  final double todayFees;
  final double todayTips;

  String get fullName =>
      [firstName, if (lastName != null) lastName].join(' ').trim();

  double get todayEarnings => todayFees + todayTips;

  String get vehicleLabel => switch (vehicleType) {
    'bici' => 'Bicicleta',
    'auto' => 'Auto',
    _ => 'Moto',
  };

  RiderProfile copyWith({bool? isOnline, bool? isAvailable}) => RiderProfile(
    userId: userId,
    firstName: firstName,
    lastName: lastName,
    email: email,
    phone: phone,
    photoUrl: photoUrl,
    vehicleType: vehicleType,
    vehiclePlate: vehiclePlate,
    ratingAvg: ratingAvg,
    totalDeliveries: totalDeliveries,
    isOnline: isOnline ?? this.isOnline,
    isAvailable: isAvailable ?? this.isAvailable,
    todayDeliveries: todayDeliveries,
    todayFees: todayFees,
    todayTips: todayTips,
  );
}

@immutable
class RiderOrderItem {
  const RiderOrderItem({
    required this.name,
    this.variant,
    required this.qty,
    this.notes,
  });

  factory RiderOrderItem.fromJson(Map<String, dynamic> json) => RiderOrderItem(
    name: _text(json['item_name_snapshot']) ?? 'Producto',
    variant: _text(json['variant_name_snapshot']),
    qty: _number(json['qty']).round(),
    notes: _text(json['notes']),
  );

  final String name;
  final String? variant;
  final int qty;
  final String? notes;
}

/// An order as the rider sees it: a pool offer (no customer identity, no
/// exact drop-off) or one of their own active deliveries (full detail).
@immutable
class RiderOrder {
  const RiderOrder({
    required this.id,
    required this.code,
    required this.status,
    required this.storeName,
    this.storeLogoUrl,
    this.branchName,
    this.branchPhone,
    this.pickupAddress,
    this.pickupReference,
    this.pickupPoint,
    this.dropDistrict,
    this.dropCity,
    this.dropAddress,
    this.dropAddressExtra,
    this.dropReference,
    this.dropPoint,
    this.customerName,
    this.customerPhone,
    this.notes,
    required this.totalAmount,
    required this.deliveryFee,
    required this.tip,
    this.paymentMethodCode,
    this.paymentMethodName,
    this.paymentStatus,
    required this.itemsCount,
    this.items = const [],
    this.distanceKm,
    this.estimatedMinutes,
    this.readyAt,
  });

  factory RiderOrder.fromJson(Map<String, dynamic> json) {
    final store = _map(json['stores']);
    final branch = _map(json['store_branches']);
    final pickup = _map(branch['addresses']);
    final drop = _map(json['addresses']);
    final delivery = _map(json['deliveries']);
    final payments = json['payments'];
    final payment = payments is List && payments.isNotEmpty
        ? _map(payments.first)
        : const <String, dynamic>{};
    final method = _map(payment['payment_methods']);
    final rawItems = json['order_items'];
    final items = rawItems is List
        ? rawItems
              .whereType<Map>()
              .map((e) => RiderOrderItem.fromJson(Map<String, dynamic>.from(e)))
              .toList(growable: false)
        : const <RiderOrderItem>[];
    final countedItems = _map(json['_count'])['order_items'];

    return RiderOrder(
      id: '${json['id'] ?? ''}',
      code: _text(json['order_code']) ?? '',
      status: _text(json['status']) ?? '',
      storeName: _text(store['name']) ?? 'Tienda',
      storeLogoUrl: _text(store['logo_url']),
      branchName: _text(branch['name']),
      branchPhone: _text(branch['phone_e164']),
      pickupAddress: _text(pickup['address_line1']),
      pickupReference: _text(pickup['reference']),
      pickupPoint: RiderPoint.fromAddress(pickup),
      dropDistrict: _text(drop['district']),
      dropCity: _text(drop['city']),
      dropAddress: _text(drop['address_line1']),
      dropAddressExtra: _text(drop['address_line2']),
      dropReference: _text(drop['reference']),
      dropPoint: RiderPoint.fromAddress(drop),
      customerName:
          _text(json['customer_name_snapshot']) ?? _text(drop['contact_name']),
      customerPhone:
          _text(json['customer_phone_snapshot']) ??
          _text(drop['contact_phone']),
      notes: _text(json['notes']),
      totalAmount: _number(json['total_amount']),
      deliveryFee: _number(json['delivery_fee_amount']),
      tip: _number(json['tip_amount']),
      paymentMethodCode: _text(method['code']),
      paymentMethodName: _text(method['name']),
      paymentStatus: _text(payment['status']),
      itemsCount: items.isNotEmpty
          ? items.fold<int>(0, (sum, item) => sum + item.qty)
          : _number(countedItems).round(),
      items: items,
      distanceKm: _optionalNumber(delivery['distance_km']),
      estimatedMinutes: _optionalNumber(delivery['estimated_minutes'])?.round(),
      readyAt: _date(json['ready_for_pickup_at']),
    );
  }

  final String id;
  final String code;
  final String status;
  final String storeName;
  final String? storeLogoUrl;
  final String? branchName;
  final String? branchPhone;
  final String? pickupAddress;
  final String? pickupReference;
  final RiderPoint? pickupPoint;
  final String? dropDistrict;
  final String? dropCity;
  final String? dropAddress;
  final String? dropAddressExtra;
  final String? dropReference;
  final RiderPoint? dropPoint;
  final String? customerName;
  final String? customerPhone;
  final String? notes;
  final double totalAmount;
  final double deliveryFee;
  final double tip;
  final String? paymentMethodCode;
  final String? paymentMethodName;
  final String? paymentStatus;
  final int itemsCount;
  final List<RiderOrderItem> items;
  final double? distanceKm;
  final int? estimatedMinutes;
  final DateTime? readyAt;

  /// What this trip pays the rider as recorded on the order.
  double get tripEarnings => deliveryFee + tip;

  /// Cash on delivery that has not been settled yet: the rider collects it.
  bool get collectsCash =>
      paymentMethodCode == 'cash' && paymentStatus != 'paid';

  /// Human drop-off area, e.g. "Castillo Grande, Tingo María".
  String get dropArea =>
      [dropDistrict, dropCity].whereType<String>().toSet().join(', ');

  /// Whether the rider is still heading to the store (vs. to the customer).
  bool get headsToStore => status == 'rider_assigned';

  /// The stop the rider is currently driving to.
  RiderPoint? get currentTarget => headsToStore ? pickupPoint : dropPoint;

  /// Shape consumed by `LiveOrderMap` (`store_location`, `delivery_location`,
  /// `rider_location`), so the rider console reuses the customer's live
  /// street-routing map unchanged.
  Map<String, dynamic> toLiveMapOrder({Map<String, dynamic>? riderLocation}) =>
      {
        'id': id,
        'status': status,
        'store_location': pickupPoint?.toJson(),
        'delivery_location': dropPoint?.toJson(),
        'rider_location': riderLocation,
      };
}

/// A finished trip in the rider's history.
@immutable
class RiderTrip {
  const RiderTrip({
    required this.id,
    required this.code,
    required this.status,
    required this.storeName,
    this.dropArea,
    required this.earnings,
    this.finishedAt,
  });

  factory RiderTrip.fromJson(Map<String, dynamic> json) {
    final drop = _map(json['addresses']);
    final area = [
      _text(drop['district']),
      _text(drop['city']),
    ].whereType<String>().toSet().join(', ');
    return RiderTrip(
      id: '${json['id'] ?? ''}',
      code: _text(json['order_code']) ?? '',
      status: _text(json['status']) ?? '',
      storeName: _text(_map(json['stores'])['name']) ?? 'Tienda',
      dropArea: area.isEmpty ? null : area,
      earnings: json['status'] == 'delivered'
          ? _number(json['delivery_fee_amount']) + _number(json['tip_amount'])
          : 0,
      finishedAt: _date(json['delivered_at']) ?? _date(json['updated_at']),
    );
  }

  final String id;
  final String code;
  final String status;
  final String storeName;
  final String? dropArea;

  /// Fee + tip for delivered trips; returned trips earn nothing.
  final double earnings;
  final DateTime? finishedAt;

  bool get delivered => status == 'delivered';
}
