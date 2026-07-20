import 'dart:math';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../models/outlet.dart';

class ClusterPolygon {
  final int clusterNumber;
  final String color;
  final List<LatLng> coordinates;

  ClusterPolygon({
    required this.clusterNumber,
    required this.color,
    required this.coordinates,
  });
}

class ClusterCentroid {
  final int clusterNumber;
  final double latitude;
  final double longitude;

  ClusterCentroid({
    required this.clusterNumber,
    required this.latitude,
    required this.longitude,
  });
}

class ClusteringResult {
  final List<Outlet> outlets;
  final List<ClusterPolygon> polygons;
  final List<ClusterCentroid> centroids;
  final int totalOutlets;
  final int totalClusters;
  final double avgOutletsPerCluster;
  final int largestClusterSize;
  final int smallestClusterSize;
  final double avgDistanceWithinClusters; // in meters

  ClusteringResult({
    required this.outlets,
    required this.polygons,
    required this.centroids,
    required this.totalOutlets,
    required this.totalClusters,
    required this.avgOutletsPerCluster,
    required this.largestClusterSize,
    required this.smallestClusterSize,
    required this.avgDistanceWithinClusters,
  });
}

class ClusteringService {
  /**
   * Distance between two coordinates in meters using the Haversine formula
   */
  static double haversineDistance(double lat1, double lon1, double lat2, double lon2) {
    const r = 6371000.0; // Earth radius in meters
    final dLat = _toRadians(lat2 - lat1);
    final dLon = _toRadians(lon2 - lon1);
    final a = sin(dLat / 2) * sin(dLat / 2) +
        cos(_toRadians(lat1)) * cos(_toRadians(lat2)) * sin(dLon / 2) * sin(dLon / 2);
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return r * c;
  }

  static double _toRadians(double degree) {
    return degree * pi / 180.0;
  }

  /**
   * Generates Golden-ratio-spaced HSL colors matching the group number
   */
  static String generateGroupColor(int groupNumber) {
    const goldenAngle = 137.50776405;
    final hue = (groupNumber * goldenAngle) % 360;
    return 'hsl(${hue.round()}, 80%, 45%)';
  }

  /**
   * Monotone Chain Convex Hull algorithm in Dart.
   * Finds the boundary points around a set of coordinates.
   */
  static List<LatLng> computeConvexHull(List<Outlet> points) {
    if (points.length < 3) return [];

    // Sort points lexicographically by latitude then longitude
    final sorted = List<Outlet>.from(points)
      ..sort((a, b) {
        if (a.latitude != b.latitude) {
          return a.latitude.compareTo(b.latitude);
        }
        return a.longitude.compareTo(b.longitude);
      });

    final lower = <Outlet>[];
    for (var i = 0; i < sorted.length; i++) {
      while (lower.length >= 2 &&
          _crossProduct(lower[lower.length - 2], lower[lower.length - 1], sorted[i]) <= 0) {
        lower.removeLast();
      }
      lower.add(sorted[i]);
    }

    final upper = <Outlet>[];
    for (var i = sorted.length - 1; i >= 0; i--) {
      while (upper.length >= 2 &&
          _crossProduct(upper[upper.length - 2], upper[upper.length - 1], sorted[i]) <= 0) {
        upper.removeLast();
      }
      upper.add(sorted[i]);
    }

    // Remove duplicates
    lower.removeLast();
    upper.removeLast();

    final hull = <Outlet>[]
      ..addAll(lower)
      ..addAll(upper);

    return hull.map((o) => LatLng(o.latitude, o.longitude)).toList();
  }

  static double _crossProduct(Outlet o1, Outlet o2, Outlet o3) {
    return (o2.longitude - o1.longitude) * (o3.latitude - o2.latitude) -
        (o2.latitude - o1.latitude) * (o3.longitude - o2.longitude);
  }

  /**
   * Spatially clusters outlets using DBSCAN
   */
  ClusteringResult cluster(List<Outlet> outlets, double radiusInMeters) {
    if (outlets.isEmpty) {
      return ClusteringResult(
        outlets: [],
        polygons: [],
        centroids: [],
        totalOutlets: 0,
        totalClusters: 0,
        avgOutletsPerCluster: 0,
        largestClusterSize: 0,
        smallestClusterSize: 0,
        avgDistanceWithinClusters: 0,
      );
    }

    final n = outlets.length;
    final labels = List<int>.filled(n, -2); // -2: unvisited, -1: noise, >=0: clusterId
    var clusterId = 0;

    // DBSCAN main loop
    for (var i = 0; i < n; i++) {
      if (labels[i] != -2) continue;

      final neighbors = _getNeighbors(outlets, i, radiusInMeters);
      if (neighbors.length < 2) {
        labels[i] = -1; // noise / isolated outlet
      } else {
        _expandCluster(outlets, labels, i, neighbors, clusterId, radiusInMeters);
        clusterId++;
      }
    }

    // Map noise outlets to their own individual single-element clusters
    var noiseCount = clusterId;
    for (var i = 0; i < n; i++) {
      if (labels[i] == -1) {
        labels[i] = noiseCount;
        noiseCount++;
      }
    }

    // Organize outlets by cluster (1-indexed)
    final clustersMap = <int, List<Outlet>>{};
    for (var i = 0; i < n; i++) {
      final displayCluster = labels[i] + 1;
      clustersMap.putIfAbsent(displayCluster, () => []).add(outlets[i]);
    }

    final clusteredOutlets = <Outlet>[];
    final polygons = <ClusterPolygon>[];
    final centroids = <ClusterCentroid>[];

    var largestClusterSize = 0;
    var smallestClusterSize = n;
    var totalDistanceSum = 0.0;
    var distanceCount = 0;

    clustersMap.forEach((clusterNumber, clusterOutlets) {
      final clusterSize = clusterOutlets.length;
      if (clusterSize > largestClusterSize) largestClusterSize = clusterSize;
      if (clusterSize < smallestClusterSize) smallestClusterSize = clusterSize;

      // 1. Centroid
      final latSum = clusterOutlets.fold<double>(0.0, (acc, o) => acc + o.latitude);
      final lngSum = clusterOutlets.fold<double>(0.0, (acc, o) => acc + o.longitude);
      final centroidLat = latSum / clusterSize;
      final centroidLng = lngSum / clusterSize;

      centroids.add(ClusterCentroid(
        clusterNumber: clusterNumber,
        latitude: centroidLat,
        longitude: centroidLng,
      ));

      final color = generateGroupColor(clusterNumber);

      // 2. Map outlets and calculate distances from centroid
      for (final o in clusterOutlets) {
        final dist = haversineDistance(o.latitude, o.longitude, centroidLat, centroidLng);
        totalDistanceSum += dist;
        distanceCount++;

        clusteredOutlets.add(o.copyWith(
          clusterNumber: clusterNumber,
          clusterColor: color,
          distanceFromCentroid: double.parse(dist.toStringAsFixed(2)),
        ));
      }

      // 3. Polygon Hull for clusterSize >= 3
      if (clusterSize >= 3) {
        final hullCoords = computeConvexHull(clusterOutlets);
        if (hullCoords.isNotEmpty) {
          polygons.add(ClusterPolygon(
            clusterNumber: clusterNumber,
            color: color,
            coordinates: hullCoords,
          ));
        }
      }
    });

    final totalClusters = clustersMap.length;
    final avgOutletsPerCluster = totalClusters > 0 ? n / totalClusters : 0.0;
    final avgDistanceWithinClusters = distanceCount > 0 ? totalDistanceSum / distanceCount : 0.0;

    return ClusteringResult(
      outlets: clusteredOutlets,
      polygons: polygons,
      centroids: centroids,
      totalOutlets: n,
      totalClusters: totalClusters,
      avgOutletsPerCluster: double.parse(avgOutletsPerCluster.toStringAsFixed(2)),
      largestClusterSize: largestClusterSize,
      smallestClusterSize: totalClusters > 0 ? smallestClusterSize : 0,
      avgDistanceWithinClusters: double.parse(avgDistanceWithinClusters.toStringAsFixed(2)),
    );
  }

  List<int> _getNeighbors(List<Outlet> outlets, int index, double radiusInMeters) {
    final neighbors = <int>[];
    final pivot = outlets[index];
    for (var i = 0; i < outlets.length; i++) {
      final target = outlets[i];
      final dist = haversineDistance(pivot.latitude, pivot.longitude, target.latitude, target.longitude);
      if (dist <= radiusInMeters) {
        neighbors.add(i);
      }
    }
    return neighbors;
  }

  void _expandCluster(
    List<Outlet> outlets,
    List<int> labels,
    int coreIndex,
    List<int> neighbors,
    int clusterId,
    double radiusInMeters,
  ) {
    labels[coreIndex] = clusterId;
    final queue = List<int>.from(neighbors);

    var idx = 0;
    while (idx < queue.length) {
      final currentPoint = queue[idx];
      idx++;

      if (labels[currentPoint] == -1) {
        labels[currentPoint] = clusterId; // border point change from noise to cluster
      }

      if (labels[currentPoint] != -2) continue;

      labels[currentPoint] = clusterId;
      final currentNeighbors = _getNeighbors(outlets, currentPoint, radiusInMeters);

      if (currentNeighbors.length >= 2) {
        for (final nIdx in currentNeighbors) {
          if (!queue.contains(nIdx)) {
            queue.add(nIdx);
          }
        }
      }
    }
  }
}
