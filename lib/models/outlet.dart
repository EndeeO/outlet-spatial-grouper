class Outlet {
  final String id;
  final String name;
  final double latitude;
  final double longitude;
  final String? street;
  final String? district;
  final String? city;
  final String? state;
  final String? country;
  final String batchId;
  int? clusterNumber;
  String? clusterColor;
  double? distanceFromCentroid; // in meters
  final bool isCentroid;

  // Optional Metadata Fields
  final String? code;
  final String? contactPerson;
  final String? phone;
  final String? segmentation;
  final String? type;

  Outlet({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    this.street,
    this.district,
    this.city,
    this.state,
    this.country,
    required this.batchId,
    this.clusterNumber,
    this.clusterColor,
    this.distanceFromCentroid,
    this.isCentroid = false,
    this.code,
    this.contactPerson,
    this.phone,
    this.segmentation,
    this.type,
  });

  factory Outlet.fromMap(Map<String, dynamic> map, String id) {
    return Outlet(
      id: id,
      name: map['name'] ?? '',
      latitude: (map['latitude'] as num).toDouble(),
      longitude: (map['longitude'] as num).toDouble(),
      street: map['street'],
      district: map['district'],
      city: map['city'],
      state: map['state'],
      country: map['country'],
      batchId: map['batchId'] ?? '',
      clusterNumber: map['clusterNumber'] ?? map['groupNumber'], // support legacy data format if loaded from Firestore
      clusterColor: map['clusterColor'] ?? map['groupColor'],
      distanceFromCentroid: map['distanceFromCentroid'] != null
          ? (map['distanceFromCentroid'] as num).toDouble()
          : null,
      isCentroid: map['isCentroid'] ?? false,
      code: map['code'],
      contactPerson: map['contactPerson'],
      phone: map['phone'],
      segmentation: map['segmentation'],
      type: map['type'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'latitude': latitude,
      'longitude': longitude,
      'street': street,
      'district': district,
      'city': city,
      'state': state,
      'country': country,
      'batchId': batchId,
      'clusterNumber': clusterNumber,
      'clusterColor': clusterColor,
      'distanceFromCentroid': distanceFromCentroid,
      'isCentroid': isCentroid,
      'code': code,
      'contactPerson': contactPerson,
      'phone': phone,
      'segmentation': segmentation,
      'type': type,
    };
  }

  Outlet copyWith({
    int? clusterNumber,
    String? clusterColor,
    double? distanceFromCentroid,
  }) {
    return Outlet(
      id: id,
      name: name,
      latitude: latitude,
      longitude: longitude,
      street: street,
      district: district,
      city: city,
      state: state,
      country: country,
      batchId: batchId,
      clusterNumber: clusterNumber ?? this.clusterNumber,
      clusterColor: clusterColor ?? this.clusterColor,
      distanceFromCentroid: distanceFromCentroid ?? this.distanceFromCentroid,
      isCentroid: isCentroid,
      code: code,
      contactPerson: contactPerson,
      phone: phone,
      segmentation: segmentation,
      type: type,
    );
  }
}

class ImportBatch {
  final String id;
  final String name;
  final DateTime createdAt;
  final int outletCount;

  ImportBatch({
    required this.id,
    required this.name,
    required this.createdAt,
    this.outletCount = 0,
  });

  factory ImportBatch.fromMap(Map<String, dynamic> map, String id, {int outletCount = 0}) {
    return ImportBatch(
      id: id,
      name: map['name'] ?? '',
      createdAt: map['createdAt'] != null
          ? DateTime.fromMillisecondsSinceEpoch(map['createdAt'])
          : DateTime.now(),
      outletCount: outletCount,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'createdAt': createdAt.millisecondsSinceEpoch,
    };
  }
}
