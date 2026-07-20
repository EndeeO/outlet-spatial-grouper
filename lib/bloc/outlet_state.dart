import 'package:flutter/foundation.dart';
import '../../models/outlet.dart';
import '../services/dbscan.dart';

@immutable
class OutletState {
  final List<ImportBatch> batches;
  final String? selectedBatchId;
  final List<Outlet> outlets; // raw
  final List<Outlet> clusteredOutlets;
  final List<ClusterPolygon> polygons;
  final List<ClusterCentroid> centroids;
  
  // Statistics
  final int totalOutlets;
  final int totalClusters;
  final double avgOutletsPerCluster;
  final int largestClusterSize;
  final int smallestClusterSize;
  final double avgDistanceWithinClusters;

  // Configuration & Interaction
  final double radius;
  final String? selectedOutletId;
  final String? hoveredOutletId;
  final int? selectedClusterNumber;
  final String mapMode; // 'roadmap', 'satellite', 'hybrid', 'terrain'
  final bool showCentroids;
  final bool showPolygons;
  final String themeMode; // 'light', 'dark'
  final bool isFullscreenMap;
  final bool isCloudConnected;
  final String searchQuery;
  final List<Outlet>? fitBoundsOutlets;

  // Loading States & Messages
  final bool isLoading;
  final bool isUploading;
  final List<String> uploadErrors;
  final String? successMessage;

  const OutletState({
    this.batches = const [],
    this.selectedBatchId,
    this.outlets = const [],
    this.clusteredOutlets = const [],
    this.polygons = const [],
    this.centroids = const [],
    this.totalOutlets = 0,
    this.totalClusters = 0,
    this.avgOutletsPerCluster = 0.0,
    this.largestClusterSize = 0,
    this.smallestClusterSize = 0,
    this.avgDistanceWithinClusters = 0.0,
    this.radius = 250.0,
    this.selectedOutletId,
    this.hoveredOutletId,
    this.selectedClusterNumber,
    this.mapMode = 'roadmap',
    this.showCentroids = true,
    this.showPolygons = true,
    this.themeMode = 'dark', // default dark mode for premium feel
    this.isFullscreenMap = false,
    this.isCloudConnected = true,
    this.searchQuery = '',
    this.fitBoundsOutlets,
    this.isLoading = false,
    this.isUploading = false,
    this.uploadErrors = const [],
    this.successMessage,
  });

  OutletState copyWith({
    List<ImportBatch>? batches,
    String? selectedBatchId,
    List<Outlet>? outlets,
    List<Outlet>? clusteredOutlets,
    List<ClusterPolygon>? polygons,
    List<ClusterCentroid>? centroids,
    int? totalOutlets,
    int? totalClusters,
    double? avgOutletsPerCluster,
    int? largestClusterSize,
    int? smallestClusterSize,
    double? avgDistanceWithinClusters,
    double? radius,
    String? selectedOutletId,
    String? hoveredOutletId,
    int? selectedClusterNumber,
    String? mapMode,
    bool? showCentroids,
    bool? showPolygons,
    String? themeMode,
    bool? isFullscreenMap,
    bool? isCloudConnected,
    String? searchQuery,
    List<Outlet>? fitBoundsOutlets,
    bool? isLoading,
    bool? isUploading,
    List<String>? uploadErrors,
    String? successMessage,
    // Helper to allow nulls
    bool clearSelectedBatch = false,
    bool clearSelectedOutlet = false,
    bool clearHoveredOutlet = false,
    bool clearSelectedCluster = false,
    bool clearSuccessMessage = false,
    bool clearFitBoundsRequest = false,
  }) {
    return OutletState(
      batches: batches ?? this.batches,
      selectedBatchId: clearSelectedBatch ? null : (selectedBatchId ?? this.selectedBatchId),
      outlets: outlets ?? this.outlets,
      clusteredOutlets: clusteredOutlets ?? this.clusteredOutlets,
      polygons: polygons ?? this.polygons,
      centroids: centroids ?? this.centroids,
      totalOutlets: totalOutlets ?? this.totalOutlets,
      totalClusters: totalClusters ?? this.totalClusters,
      avgOutletsPerCluster: avgOutletsPerCluster ?? this.avgOutletsPerCluster,
      largestClusterSize: largestClusterSize ?? this.largestClusterSize,
      smallestClusterSize: smallestClusterSize ?? this.smallestClusterSize,
      avgDistanceWithinClusters: avgDistanceWithinClusters ?? this.avgDistanceWithinClusters,
      radius: radius ?? this.radius,
      selectedOutletId: clearSelectedOutlet ? null : (selectedOutletId ?? this.selectedOutletId),
      hoveredOutletId: clearHoveredOutlet ? null : (hoveredOutletId ?? this.hoveredOutletId),
      selectedClusterNumber: clearSelectedCluster ? null : (selectedClusterNumber ?? this.selectedClusterNumber),
      mapMode: mapMode ?? this.mapMode,
      showCentroids: showCentroids ?? this.showCentroids,
      showPolygons: showPolygons ?? this.showPolygons,
      themeMode: themeMode ?? this.themeMode,
      isFullscreenMap: isFullscreenMap ?? this.isFullscreenMap,
      isCloudConnected: isCloudConnected ?? this.isCloudConnected,
      searchQuery: searchQuery ?? this.searchQuery,
      fitBoundsOutlets: clearFitBoundsRequest ? null : (fitBoundsOutlets ?? this.fitBoundsOutlets),
      isLoading: isLoading ?? this.isLoading,
      isUploading: isUploading ?? this.isUploading,
      uploadErrors: uploadErrors ?? this.uploadErrors,
      successMessage: clearSuccessMessage ? null : (successMessage ?? this.successMessage),
    );
  }
}
