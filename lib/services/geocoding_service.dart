import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;

class GeocodedAddress {
  final String formattedAddress;
  final String? street;
  final String? district;
  final String? city;
  final String? state;
  final String? country;

  GeocodedAddress({
    required this.formattedAddress,
    this.street,
    this.district,
    this.city,
    this.state,
    this.country,
  });

  factory GeocodedAddress.fromMap(Map<String, dynamic> map) {
    return GeocodedAddress(
      formattedAddress: map['formattedAddress'] ?? '',
      street: map['street'],
      district: map['district'],
      city: map['city'],
      state: map['state'],
      country: map['country'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'formattedAddress': formattedAddress,
      'street': street,
      'district': district,
      'city': city,
      'state': state,
      'country': country,
    };
  }
}

class GeocodingService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final String apiKey;

  GeocodingService({required this.apiKey});

  /**
   * Reverse geocodes coordinate with Firestore caching.
   * Rounds to 8 decimals (~1.1mm grid) to optimize cache hits.
   */
  Future<GeocodedAddress> reverseGeocode(double latitude, double longitude) async {
    final lat = (latitude * 100000000).round() / 100000000;
    final lng = (longitude * 100000000).round() / 100000000;
    final cacheKey = '$lat,$lng';

    try {
      print('[Geocoding] Checking cache for: $cacheKey');
      // 1. Check Firestore Cache (with timeout)
      final doc = await _firestore
          .collection('geocode_cache')
          .doc(cacheKey)
          .get()
          .timeout(const Duration(seconds: 2));
      if (doc.exists && doc.data() != null) {
        print('[Geocoding] Cache HIT for: $cacheKey');
        return GeocodedAddress.fromMap(doc.data()!);
      }

      print('[Geocoding] Cache MISS for: $cacheKey. Fetching address...');
      // 2. Fetch Address
      GeocodedAddress address;
      if (apiKey.isNotEmpty && apiKey != 'YOUR_GOOGLE_MAPS_API_KEY') {
        address = await _queryGoogleGeocoding(lat, lng).timeout(const Duration(seconds: 4));
      } else {
        address = _generateMockAddress(lat, lng);
      }

      // 3. Cache it (non-blocking write)
      try {
        print('[Geocoding] Caching address for: $cacheKey');
        await _firestore
            .collection('geocode_cache')
            .doc(cacheKey)
            .set(address.toMap())
            .timeout(const Duration(seconds: 2));
      } catch (cacheError) {
        print('[Geocoding] Firestore Cache write error (non-fatal): $cacheError');
      }

      return address;
    } catch (e) {
      // Fallback in case of errors or timeouts
      print('[Geocoding] Error or timeout for $cacheKey (falling back to mock): $e');
      return _generateMockAddress(lat, lng);
    }
  }

  Future<GeocodedAddress> _queryGoogleGeocoding(double lat, double lng) async {
    final url = 'https://maps.googleapis.com/maps/api/geocode/json?latlng=$lat,$lng&key=$apiKey';
    final response = await http.get(Uri.parse(url));

    if (response.statusCode != 200) {
      throw Exception('HTTP error: ${response.statusCode}');
    }

    final data = json.decode(response.body);
    if (data['status'] != 'OK') {
      throw Exception('Google API error: ${data['status']}');
    }

    final results = data['results'] as List;
    if (results.isEmpty) {
      throw Exception('No address results found');
    }

    final firstResult = results[0];
    final components = firstResult['address_components'] as List;
    final formattedAddress = firstResult['formatted_address'] as String;

    String getComponent(List<String> types) {
      for (final c in components) {
        final cTypes = c['types'] as List;
        if (cTypes.any((t) => types.contains(t))) {
          return c['long_name'] ?? '';
        }
      }
      return '';
    }

    final streetNumber = getComponent(['street_number']);
    final route = getComponent(['route']);
    final street = route.isNotEmpty
        ? (streetNumber.isNotEmpty ? '$streetNumber $route' : route)
        : '';

    return GeocodedAddress(
      formattedAddress: formattedAddress,
      street: street.isNotEmpty ? street : null,
      district: getComponent(['sublocality', 'neighborhood']).isNotEmpty
          ? getComponent(['sublocality', 'neighborhood'])
          : null,
      city: getComponent(['locality']).isNotEmpty ? getComponent(['locality']) : null,
      state: getComponent(['administrative_area_level_1']).isNotEmpty
          ? getComponent(['administrative_area_level_1'])
          : null,
      country: getComponent(['country']).isNotEmpty ? getComponent(['country']) : null,
    );
  }

  GeocodedAddress _generateMockAddress(double lat, double lng) {
    final street = 'Street ${lat.abs().round()}';
    final district = 'District ${lng.abs().round()}';
    const city = 'Spatial City';
    const state = 'GIS State';
    const country = 'Mapping Country';
    return GeocodedAddress(
      formattedAddress: '$street, $district, $city, $state, $country',
      street: street,
      district: district,
      city: city,
      state: state,
      country: country,
    );
  }
}
