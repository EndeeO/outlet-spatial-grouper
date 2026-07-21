import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:outlet_grouper_flutter/models/outlet.dart';
import 'package:outlet_grouper_flutter/services/dbscan.dart';
import 'package:outlet_grouper_flutter/services/excel_service.dart';

void main() {
  group('Clustering Service Tests', () {
    final clusteringService = ClusteringService();

    test('Haversine Distance calculation matches mathematical expectation', () {
      // Coordinates of Eiffel Tower (48.8584, 2.2945)
      // Coordinates of Arc de Triomphe (48.8738, 2.2950)
      // Approximate distance is around 1715 meters
      final dist = ClusteringService.haversineDistance(
        48.8584, 2.2945,
        48.8738, 2.2950,
      );

      expect(dist, closeTo(1715.0, 20.0)); // within 20m variance
    });

    test('Convex Hull algorithm handles simple triangle boundary', () {
      final points = [
        Outlet(id: '1', name: 'A', latitude: 0.0, longitude: 0.0, batchId: 'b'),
        Outlet(id: '2', name: 'B', latitude: 2.0, longitude: 0.0, batchId: 'b'),
        Outlet(id: '3', name: 'C', latitude: 1.0, longitude: 2.0, batchId: 'b'),
        Outlet(id: '4', name: 'Inside', latitude: 1.0, longitude: 0.5, batchId: 'b'), // internal point
      ];

      final hull = ClusteringService.computeConvexHull(points);

      expect(hull.length, equals(3));
      // Bounding points must not contain the internal point
      expect(hull, contains(const LatLng(0.0, 0.0)));
      expect(hull, contains(const LatLng(2.0, 0.0)));
      expect(hull, contains(const LatLng(1.0, 2.0)));
      expect(hull, isNot(contains(const LatLng(1.0, 0.5))));
    });

    test('DBSCAN groups dense points and isolates noise correctly', () {
      // Cluster A (3 points close to 40.7128, -74.0060 - NYC)
      // Cluster B (2 points close to 34.0522, -118.2437 - LA)
      // Noise Point (1 point in Chicago)
      final outlets = [
        // Cluster A
        Outlet(id: 'a1', name: 'NYC 1', latitude: 40.7128, longitude: -74.0060, batchId: 'b1'),
        Outlet(id: 'a2', name: 'NYC 2', latitude: 40.7130, longitude: -74.0065, batchId: 'b1'),
        Outlet(id: 'a3', name: 'NYC 3', latitude: 40.7125, longitude: -74.0055, batchId: 'b1'),
        
        // Cluster B
        Outlet(id: 'b1', name: 'LA 1', latitude: 34.0522, longitude: -118.2437, batchId: 'b1'),
        Outlet(id: 'b2', name: 'LA 2', latitude: 34.0525, longitude: -118.2440, batchId: 'b1'),
        
        // Noise (Chicago)
        Outlet(id: 'noise', name: 'Chicago', latitude: 41.8781, longitude: -87.6298, batchId: 'b1'),
      ];

      // Cluster with a 1000m (1km) radius
      final result = clusteringService.cluster(outlets, 1000.0);

      expect(result.totalOutlets, equals(6));
      expect(result.totalClusters, equals(3)); // Cluster 1 (NYC), Cluster 2 (LA), Cluster 3 (Chicago - noise gets its own ID)
      
      // Verify cluster sizes
      final nycCluster = result.outlets.where((o) => o.name.contains('NYC'));
      final laCluster = result.outlets.where((o) => o.name.contains('LA'));
      final chicagoCluster = result.outlets.where((o) => o.name.contains('Chicago'));

      // Each cluster should have a unique cluster number
      final nycClusterNumber = nycCluster.first.clusterNumber;
      final laClusterNumber = laCluster.first.clusterNumber;
      final chicagoClusterNumber = chicagoCluster.first.clusterNumber;

      expect(nycClusterNumber, isNotNull);
      expect(laClusterNumber, isNotNull);
      expect(chicagoClusterNumber, isNotNull);

      expect(nycCluster.every((o) => o.clusterNumber == nycClusterNumber), isTrue);
      expect(laCluster.every((o) => o.clusterNumber == laClusterNumber), isTrue);
      expect(chicagoCluster.every((o) => o.clusterNumber == chicagoClusterNumber), isTrue);

      expect(nycClusterNumber, isNot(equals(laClusterNumber)));
      expect(nycClusterNumber, isNot(equals(chicagoClusterNumber)));
      expect(laClusterNumber, isNot(equals(chicagoClusterNumber)));
    });

    test('ExcelService inspectSheets and multi-sheet target parsing works', () {
      final excelService = ExcelService();
      final bytes = excelService.generateTemplateExcel();

      expect(bytes, isNotNull);
      if (bytes != null) {
        final sheets = excelService.inspectSheets(bytes);
        expect(sheets.isNotEmpty, isTrue);
        expect(sheets.values.first, equals(1)); // 1 sample row

        final result = excelService.parseAndValidateExcel(bytes, targetSheets: sheets.keys.toList());
        expect(result.isValid, isTrue);
        expect(result.data.length, equals(1));
        expect(result.data.first['name'], contains('Eiffel Tower Cafe'));
      }
    });
  });
}
