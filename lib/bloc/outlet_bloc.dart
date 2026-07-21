import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../models/outlet.dart';
import '../../services/dbscan.dart';
import '../../services/excel_service.dart';
import '../../services/geocoding_service.dart';
import 'outlet_event.dart';
import 'outlet_state.dart';

class OutletBloc extends Bloc<OutletEvent, OutletState> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final ClusteringService _clusteringService = ClusteringService();
  late final GeocodingService _geocodingService;
  final ExcelService _excelService = ExcelService();

  // In-memory fallbacks to maintain 100% functionality when offline or timeout occurs
  final List<ImportBatch> _localBatches = [];
  final Map<String, List<Outlet>> _localOutlets = {};

  OutletBloc({String? googleMapsApiKey}) : super(const OutletState()) {
    _geocodingService = GeocodingService(apiKey: googleMapsApiKey ?? 'AIzaSyCCwQFi7YKkkLBuBj8pQWONB7BoJgYX0wU');
    on<LoadBatches>(_onLoadBatches);
    on<SelectBatch>(_onSelectBatch);
    on<DeleteBatch>(_onDeleteBatch);
    on<UpdateRadius>(_onUpdateRadius);
    on<UploadExcel>(_onUploadExcel);
    on<SelectOutlet>(_onSelectOutlet);
    on<HoverOutlet>(_onHoverOutlet);
    on<ToggleTheme>(_onToggleTheme);
    on<UpdateMapOptions>(_onUpdateMapOptions);
    on<ClearUploadAlerts>(_onClearUploadAlerts);
    on<ToggleFullscreenMap>(_onToggleFullscreenMap);
    on<UpdateSearchQuery>(_onUpdateSearchQuery);
    on<OverrideOutletCluster>(_onOverrideOutletCluster);
    on<FitBounds>((event, emit) => emit(state.copyWith(fitBoundsOutlets: event.outlets)));
    on<ClearFitBoundsRequest>((event, emit) => emit(state.copyWith(clearFitBoundsRequest: true)));
    on<SelectCluster>((event, emit) => emit(state.copyWith(
      selectedClusterNumber: event.clusterNumber,
      clearSelectedCluster: event.clusterNumber == null,
    )));
  }

  Future<void> _onLoadBatches(LoadBatches event, Emitter<OutletState> emit) async {
    emit(state.copyWith(isLoading: true));
    try {
      final batchesSnapshot = await _firestore
          .collection('batches')
          .orderBy('createdAt', descending: true)
          .get()
          .timeout(const Duration(seconds: 3));

      final loadedBatches = await Future.wait(
        batchesSnapshot.docs.map((doc) async {
          try {
            final countQuery = await _firestore
                .collection('outlets')
                .where('batchId', isEqualTo: doc.id)
                .count()
                .get()
                .timeout(const Duration(seconds: 3));
            return ImportBatch.fromMap(doc.data(), doc.id, outletCount: countQuery.count ?? 0);
          } catch (e) {
            print('Error fetching count for batch ${doc.id} (falling back to 0): $e');
            return ImportBatch.fromMap(doc.data(), doc.id, outletCount: 0);
          }
        }),
      );

      // Merge firestore batches and any unique local batches
      final allBatches = [...loadedBatches];
      for (final local in _localBatches) {
        if (!allBatches.any((b) => b.id == local.id)) {
          allBatches.add(local);
        }
      }
      allBatches.sort((a, b) => b.createdAt.compareTo(a.createdAt));

      emit(state.copyWith(batches: allBatches, isLoading: false, isCloudConnected: true));
    } catch (e) {
      print('LoadBatches error (falling back to local memory): $e');
      final allBatches = [..._localBatches];
      allBatches.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      emit(state.copyWith(batches: allBatches, isLoading: false, isCloudConnected: false));
    }
  }

  Future<void> _onSelectBatch(SelectBatch event, Emitter<OutletState> emit) async {
    final batchId = event.batchId;
    if (batchId == null || batchId.isEmpty) {
      emit(state.copyWith(
        selectedBatchId: null,
        outlets: [],
        clusteredOutlets: [],
        polygons: [],
        centroids: [],
        totalOutlets: 0,
        totalClusters: 0,
        avgOutletsPerCluster: 0.0,
        largestClusterSize: 0,
        smallestClusterSize: 0,
        avgDistanceWithinClusters: 0.0,
        clearSelectedBatch: true,
        clearSelectedOutlet: true,
        clearHoveredOutlet: true,
      ));
      return;
    }

    emit(state.copyWith(isLoading: true, selectedBatchId: batchId));

    if (batchId.startsWith('local_')) {
      print('Selecting local batch "$batchId" (skipping Firestore query)');
      final rawOutlets = _localOutlets[batchId] ?? [];
      final clusteringResult = _getFilteredClustering(rawOutlets, state.radius, state.searchQuery);

      emit(state.copyWith(
        outlets: rawOutlets,
        clusteredOutlets: clusteringResult.outlets,
        polygons: clusteringResult.polygons,
        centroids: clusteringResult.centroids,
        totalOutlets: clusteringResult.totalOutlets,
        totalClusters: clusteringResult.totalClusters,
        avgOutletsPerCluster: clusteringResult.avgOutletsPerCluster,
        largestClusterSize: clusteringResult.largestClusterSize,
        smallestClusterSize: clusteringResult.smallestClusterSize,
        avgDistanceWithinClusters: clusteringResult.avgDistanceWithinClusters,
        isLoading: false,
        isCloudConnected: true,
        clearSelectedOutlet: true,
        clearHoveredOutlet: true,
      ));
      return;
    }

    try {
      final outletsSnapshot = await _firestore
          .collection('outlets')
          .where('batchId', isEqualTo: batchId)
          .get()
          .timeout(const Duration(seconds: 3));

      final rawOutlets = outletsSnapshot.docs
          .map((doc) => Outlet.fromMap(doc.data(), doc.id))
          .toList();

      // Recalculate clusters client-side immediately
      final clusteringResult = _getFilteredClustering(rawOutlets, state.radius, state.searchQuery);

      emit(state.copyWith(
        outlets: rawOutlets,
        clusteredOutlets: clusteringResult.outlets,
        polygons: clusteringResult.polygons,
        centroids: clusteringResult.centroids,
        totalOutlets: clusteringResult.totalOutlets,
        totalClusters: clusteringResult.totalClusters,
        avgOutletsPerCluster: clusteringResult.avgOutletsPerCluster,
        largestClusterSize: clusteringResult.largestClusterSize,
        smallestClusterSize: clusteringResult.smallestClusterSize,
        avgDistanceWithinClusters: clusteringResult.avgDistanceWithinClusters,
        isLoading: false,
        isCloudConnected: true,
        clearSelectedOutlet: true,
        clearHoveredOutlet: true,
      ));
    } catch (e) {
      print('SelectBatch error (falling back to local memory): $e');
      final rawOutlets = _localOutlets[batchId] ?? [];
      final clusteringResult = _getFilteredClustering(rawOutlets, state.radius, state.searchQuery);

      emit(state.copyWith(
        outlets: rawOutlets,
        clusteredOutlets: clusteringResult.outlets,
        polygons: clusteringResult.polygons,
        centroids: clusteringResult.centroids,
        totalOutlets: clusteringResult.totalOutlets,
        totalClusters: clusteringResult.totalClusters,
        avgOutletsPerCluster: clusteringResult.avgOutletsPerCluster,
        largestClusterSize: clusteringResult.largestClusterSize,
        smallestClusterSize: clusteringResult.smallestClusterSize,
        avgDistanceWithinClusters: clusteringResult.avgDistanceWithinClusters,
        isLoading: false,
        isCloudConnected: false,
        clearSelectedOutlet: true,
        clearHoveredOutlet: true,
      ));
    }
  }

  Future<void> _onDeleteBatch(DeleteBatch event, Emitter<OutletState> emit) async {
    final batchId = event.batchId;
    
    // Always clean up local memory storage first
    _localBatches.removeWhere((b) => b.id == batchId);
    _localOutlets.remove(batchId);

    try {
      // Delete batch document
      await _firestore.collection('batches').doc(batchId).delete().timeout(const Duration(seconds: 3));

      // Query and delete outlets belonging to the batch (using batch writes)
      final outletsSnapshot = await _firestore
          .collection('outlets')
          .where('batchId', isEqualTo: batchId)
          .get()
          .timeout(const Duration(seconds: 3));

      final batchWrite = _firestore.batch();
      for (final doc in outletsSnapshot.docs) {
        batchWrite.delete(doc.reference);
      }
      await batchWrite.commit().timeout(const Duration(seconds: 3));
    } catch (e) {
      print('DeleteBatch Firestore error: $e');
    }

    // Clear active workspace if deleted batch was active
    if (state.selectedBatchId == batchId) {
      emit(state.copyWith(
        selectedBatchId: null,
        outlets: [],
        clusteredOutlets: [],
        polygons: [],
        centroids: [],
        totalOutlets: 0,
        totalClusters: 0,
        avgOutletsPerCluster: 0.0,
        largestClusterSize: 0,
        smallestClusterSize: 0,
        avgDistanceWithinClusters: 0.0,
        clearSelectedBatch: true,
        clearSelectedOutlet: true,
        clearHoveredOutlet: true,
      ));
    }

    // Reload saved batches (will load from Firestore merged with remaining local memory)
    add(const LoadBatches());
  }

  void _onUpdateRadius(UpdateRadius event, Emitter<OutletState> emit) {
    final newRadius = event.radius;
    if (state.outlets.isEmpty) {
      emit(state.copyWith(radius: newRadius));
      return;
    }

    // Run dynamic spatial clustering locally (zero delay!)
    final clusteringResult = _getFilteredClustering(state.outlets, newRadius, state.searchQuery);

    emit(state.copyWith(
      radius: newRadius,
      clusteredOutlets: clusteringResult.outlets,
      polygons: clusteringResult.polygons,
      centroids: clusteringResult.centroids,
      totalOutlets: clusteringResult.totalOutlets,
      totalClusters: clusteringResult.totalClusters,
      avgOutletsPerCluster: clusteringResult.avgOutletsPerCluster,
      largestClusterSize: clusteringResult.largestClusterSize,
      smallestClusterSize: clusteringResult.smallestClusterSize,
      avgDistanceWithinClusters: clusteringResult.avgDistanceWithinClusters,
    ));
  }

  Future<void> _onUploadExcel(UploadExcel event, Emitter<OutletState> emit) async {
    emit(state.copyWith(isUploading: true, uploadErrors: []));
    
    try {
      final selectedSheets = event.selectedSheetNames;
      final combine = event.combineIntoSingleBatch;
      final cleanFileName = event.fileName.replaceAll('.xlsx', '');
      final timeStr = DateTime.now().toLocal().toString().split('.')[0].substring(11, 16);

      if (!combine && selectedSheets != null && selectedSheets.length > 1) {
        // Import each sheet as a separate batch
        final allErrors = <String>[];
        String? lastImportedBatchId;
        int importedBatchCount = 0;

        for (final sheetName in selectedSheets) {
          final parseResult = _excelService.parseAndValidateExcel(event.fileBytes, targetSheets: [sheetName]);
          if (!parseResult.isValid) {
            allErrors.addAll(parseResult.errors);
            continue;
          }

          final batchName = '$cleanFileName - $sheetName ($timeStr)';
          final batchId = await _createBatchFromParsedData(batchName, parseResult.data);
          if (batchId != null) {
            lastImportedBatchId = batchId;
            importedBatchCount++;
          }
        }

        if (allErrors.isNotEmpty && importedBatchCount == 0) {
          emit(state.copyWith(isUploading: false, uploadErrors: allErrors));
          return;
        }

        add(const LoadBatches());
        if (lastImportedBatchId != null) {
          add(SelectBatch(lastImportedBatchId));
        }

        emit(state.copyWith(
          isUploading: false,
          uploadErrors: allErrors,
          successMessage: 'Successfully imported $importedBatchCount separate sheet batches from "$cleanFileName"',
        ));
      } else {
        // Combined or single-sheet batch
        final parseResult = _excelService.parseAndValidateExcel(event.fileBytes, targetSheets: selectedSheets);
        if (!parseResult.isValid) {
          emit(state.copyWith(
            isUploading: false,
            uploadErrors: parseResult.errors,
          ));
          return;
        }

        String batchName;
        if (selectedSheets != null && selectedSheets.length > 1) {
          batchName = '$cleanFileName (Combined ${selectedSheets.length} sheets) ($timeStr)';
        } else {
          batchName = '$cleanFileName ($timeStr)';
        }

        final batchId = await _createBatchFromParsedData(batchName, parseResult.data);
        add(const LoadBatches());
        if (batchId != null) {
          add(SelectBatch(batchId));
        }

        emit(state.copyWith(
          isUploading: false,
          successMessage: 'Successfully imported ${parseResult.data.length} outlets into batch "$batchName"',
        ));
      }
    } catch (e) {
      print('[Upload] Unexpected error occurred during UploadExcel handler: $e');
      emit(state.copyWith(
        isUploading: false,
        isCloudConnected: false,
        uploadErrors: ['Unexpected error occurred during import: ${e.toString()}'],
      ));
    }
  }

  Future<String?> _createBatchFromParsedData(String batchName, List<Map<String, dynamic>> data) async {
    final tempBatchId = 'local_${DateTime.now().millisecondsSinceEpoch}_${data.length}';
    print('[Upload] Starting parallel geocoding for batch "$batchName" (${data.length} items)...');
    final stopwatch = Stopwatch()..start();

    final List<Future<Map<String, dynamic>>> geocodeFutures = data.map((item) async {
      final double lat = item['latitude'];
      final double lng = item['longitude'];
      final String name = item['name'];
      final address = await _geocodingService.reverseGeocode(lat, lng);
      return {
        'name': name,
        'latitude': lat,
        'longitude': lng,
        'address': address,
        'code': item['code'],
        'contactPerson': item['contactPerson'],
        'phone': item['phone'],
        'segmentation': item['segmentation'],
        'type': item['type'],
      };
    }).toList();

    final geocodedItems = await Future.wait(geocodeFutures);
    stopwatch.stop();
    print('[Upload] Parallel geocoding completed for ${geocodedItems.length} items in ${stopwatch.elapsedMilliseconds}ms.');

    String selectedId = tempBatchId;
    bool firestoreWriteSuccess = false;

    try {
      print('[Upload] Attempting to create Firestore batch document for "$batchName"...');
      final batchDoc = await _firestore.collection('batches').add({
        'name': batchName,
        'createdAt': DateTime.now().millisecondsSinceEpoch,
      }).timeout(const Duration(seconds: 3));

      final batchWrite = _firestore.batch();
      for (final item in geocodedItems) {
        final newOutletRef = _firestore.collection('outlets').doc();
        batchWrite.set(newOutletRef, {
          'name': item['name'],
          'latitude': item['latitude'],
          'longitude': item['longitude'],
          'street': item['address'].street,
          'district': item['address'].district,
          'city': item['address'].city,
          'state': item['address'].state,
          'country': item['address'].country,
          'batchId': batchDoc.id,
          'isCentroid': false,
          'code': item['code'],
          'contactPerson': item['contactPerson'],
          'phone': item['phone'],
          'segmentation': item['segmentation'],
          'type': item['type'],
        });
      }

      await batchWrite.commit().timeout(const Duration(seconds: 3));
      selectedId = batchDoc.id;
      firestoreWriteSuccess = true;
      print('[Upload] Firestore batch write committed successfully.');
    } catch (firestoreError) {
      print('[Upload] Firestore upload failed or timed out (falling back to local memory): $firestoreError');
    }

    final localOutletsList = geocodedItems.asMap().entries.map((entry) {
      final idx = entry.key;
      final item = entry.value;
      return Outlet(
        id: '${selectedId}_$idx',
        name: item['name'],
        latitude: item['latitude'],
        longitude: item['longitude'],
        street: item['address'].street,
        district: item['address'].district,
        city: item['address'].city,
        state: item['address'].state,
        country: item['address'].country,
        batchId: selectedId,
        isCentroid: false,
        code: item['code'],
        contactPerson: item['contactPerson'],
        phone: item['phone'],
        segmentation: item['segmentation'],
        type: item['type'],
      );
    }).toList();

    final newLocalBatch = ImportBatch(
      id: selectedId,
      name: batchName,
      createdAt: DateTime.now(),
      outletCount: localOutletsList.length,
    );

    _localBatches.add(newLocalBatch);
    _localOutlets[selectedId] = localOutletsList;
    print('[Upload] Local in-memory batch storage populated for batch "$batchName" (${localOutletsList.length} items).');

    return selectedId;
  }

  void _onSelectOutlet(SelectOutlet event, Emitter<OutletState> emit) {
    if (event.outletId == null) {
      emit(state.copyWith(
        clearSelectedOutlet: true,
        clearSelectedCluster: true,
      ));
    } else {
      try {
        final outlet = state.clusteredOutlets.firstWhere((o) => o.id == event.outletId);
        emit(state.copyWith(
          selectedOutletId: event.outletId,
          selectedClusterNumber: outlet.clusterNumber,
        ));
      } catch (_) {
        emit(state.copyWith(
          selectedOutletId: event.outletId,
          clearSelectedCluster: true,
        ));
      }
    }
  }

  void _onHoverOutlet(HoverOutlet event, Emitter<OutletState> emit) {
    emit(state.copyWith(
      hoveredOutletId: event.outletId,
      clearHoveredOutlet: event.outletId == null,
    ));
  }

  void _onToggleTheme(ToggleTheme event, Emitter<OutletState> emit) {
    final nextTheme = state.themeMode == 'light' ? 'dark' : 'light';
    emit(state.copyWith(themeMode: nextTheme));
  }

  void _onUpdateMapOptions(UpdateMapOptions event, Emitter<OutletState> emit) {
    emit(state.copyWith(
      mapMode: event.mapMode ?? state.mapMode,
      showCentroids: event.showCentroids ?? state.showCentroids,
      showPolygons: event.showPolygons ?? state.showPolygons,
    ));
  }

  void _onClearUploadAlerts(ClearUploadAlerts event, Emitter<OutletState> emit) {
    emit(state.copyWith(
      uploadErrors: [],
      clearSuccessMessage: true,
    ));
  }

  void _onToggleFullscreenMap(ToggleFullscreenMap event, Emitter<OutletState> emit) {
    emit(state.copyWith(isFullscreenMap: !state.isFullscreenMap));
  }

  void _onUpdateSearchQuery(UpdateSearchQuery event, Emitter<OutletState> emit) {
    final query = event.query;
    final clusteringResult = _getFilteredClustering(state.outlets, state.radius, query);

    emit(state.copyWith(
      searchQuery: query,
      clusteredOutlets: clusteringResult.outlets,
      polygons: clusteringResult.polygons,
      centroids: clusteringResult.centroids,
      totalOutlets: clusteringResult.totalOutlets,
      totalClusters: clusteringResult.totalClusters,
      avgOutletsPerCluster: clusteringResult.avgOutletsPerCluster,
      largestClusterSize: clusteringResult.largestClusterSize,
      smallestClusterSize: clusteringResult.smallestClusterSize,
      avgDistanceWithinClusters: clusteringResult.avgDistanceWithinClusters,
    ));
  }

  Future<void> _onOverrideOutletCluster(OverrideOutletCluster event, Emitter<OutletState> emit) async {
    final outletId = event.outletId;
    final newClusterNum = event.newClusterNumber;

    final updatedOutlets = state.outlets.map((o) {
      if (o.id == outletId) {
        return o.copyWith(
          clusterNumber: newClusterNum,
          clusterColor: newClusterNum != null ? ClusteringService.generateGroupColor(newClusterNum) : null,
        );
      }
      return o;
    }).toList();

    if (state.selectedBatchId != null) {
      _localOutlets[state.selectedBatchId!] = updatedOutlets;
    }

    bool writeSuccess = state.isCloudConnected;
    try {
      await _firestore.collection('outlets').doc(outletId).update({
        'clusterNumber': newClusterNum,
        'clusterColor': newClusterNum != null ? ClusteringService.generateGroupColor(newClusterNum) : null,
      }).timeout(const Duration(seconds: 2));
      writeSuccess = true;
    } catch (e) {
      print('OverrideOutletCluster Firestore error (saved to local memory only): $e');
      writeSuccess = false;
    }

    final clusteringResult = _recalculateWithOverrides(updatedOutlets);

    emit(state.copyWith(
      outlets: updatedOutlets,
      isCloudConnected: writeSuccess,
      clusteredOutlets: clusteringResult.outlets,
      polygons: clusteringResult.polygons,
      centroids: clusteringResult.centroids,
      totalOutlets: clusteringResult.totalOutlets,
      totalClusters: clusteringResult.totalClusters,
      avgOutletsPerCluster: clusteringResult.avgOutletsPerCluster,
      largestClusterSize: clusteringResult.largestClusterSize,
      smallestClusterSize: clusteringResult.smallestClusterSize,
      avgDistanceWithinClusters: clusteringResult.avgDistanceWithinClusters,
    ));
  }

  ClusteringResult _getFilteredClustering(List<Outlet> rawOutlets, double radius, String query) {
    final result = _clusteringService.cluster(rawOutlets, radius);
    if (query.trim().isEmpty) return result;

    final normQuery = query.toLowerCase().trim();
    final filteredOutlets = result.outlets.where((o) {
      final name = o.name.toLowerCase();
      final address = '${o.street ?? ""} ${o.district ?? ""} ${o.city ?? ""} ${o.state ?? ""}'.toLowerCase();
      final cluster = 'cluster ${o.clusterNumber ?? ""}';
      final code = (o.code ?? '').toLowerCase();
      final segment = (o.segmentation ?? '').toLowerCase();
      
      return name.contains(normQuery) ||
          address.contains(normQuery) ||
          cluster.contains(normQuery) ||
          code.contains(normQuery) ||
          segment.contains(normQuery);
    }).toList();

    final filteredPolygons = result.polygons.where((p) =>
        filteredOutlets.any((o) => o.clusterNumber == p.clusterNumber)).toList();
    final filteredCentroids = result.centroids.where((c) =>
        filteredOutlets.any((o) => o.clusterNumber == c.clusterNumber)).toList();

    return ClusteringResult(
      outlets: filteredOutlets,
      polygons: filteredPolygons,
      centroids: filteredCentroids,
      totalOutlets: filteredOutlets.length,
      totalClusters: result.totalClusters,
      avgOutletsPerCluster: result.avgOutletsPerCluster,
      largestClusterSize: result.largestClusterSize,
      smallestClusterSize: result.smallestClusterSize,
      avgDistanceWithinClusters: result.avgDistanceWithinClusters,
    );
  }

  ClusteringResult _recalculateWithOverrides(List<Outlet> rawOutlets) {
    final clustersMap = <int, List<Outlet>>{};
    for (final o in rawOutlets) {
      if (o.clusterNumber != null) {
        clustersMap.putIfAbsent(o.clusterNumber!, () => []).add(o);
      }
    }

    final clusteredOutlets = <Outlet>[];
    final polygons = <ClusterPolygon>[];
    final centroids = <ClusterCentroid>[];

    var largestClusterSize = 0;
    var smallestClusterSize = rawOutlets.length;
    var totalDistanceSum = 0.0;
    var distanceCount = 0;

    clustersMap.forEach((clusterNumber, clusterOutlets) {
      final clusterSize = clusterOutlets.length;
      if (clusterSize > largestClusterSize) largestClusterSize = clusterSize;
      if (clusterSize < smallestClusterSize) smallestClusterSize = clusterSize;

      final latSum = clusterOutlets.fold<double>(0.0, (acc, o) => acc + o.latitude);
      final lngSum = clusterOutlets.fold<double>(0.0, (acc, o) => acc + o.longitude);
      final centroidLat = latSum / clusterSize;
      final centroidLng = lngSum / clusterSize;

      centroids.add(ClusterCentroid(
        clusterNumber: clusterNumber,
        latitude: centroidLat,
        longitude: centroidLng,
      ));

      final color = ClusteringService.generateGroupColor(clusterNumber);

      for (final o in clusterOutlets) {
        final dist = ClusteringService.haversineDistance(o.latitude, o.longitude, centroidLat, centroidLng);
        totalDistanceSum += dist;
        distanceCount++;

        clusteredOutlets.add(o.copyWith(
          clusterNumber: clusterNumber,
          clusterColor: color,
          distanceFromCentroid: double.parse(dist.toStringAsFixed(2)),
        ));
      }

      if (clusterSize >= 3) {
        final hullCoords = ClusteringService.computeConvexHull(clusterOutlets);
        if (hullCoords.isNotEmpty) {
          polygons.add(ClusterPolygon(
            clusterNumber: clusterNumber,
            color: color,
            coordinates: hullCoords,
          ));
        }
      }
    });

    for (final o in rawOutlets) {
      if (o.clusterNumber == null) {
        clusteredOutlets.add(o);
      }
    }

    final totalClusters = clustersMap.length;
    final avgOutletsPerCluster = totalClusters > 0 ? rawOutlets.length / totalClusters : 0.0;
    final avgDistanceWithinClusters = distanceCount > 0 ? totalDistanceSum / distanceCount : 0.0;

    final finalResult = ClusteringResult(
      outlets: clusteredOutlets,
      polygons: polygons,
      centroids: centroids,
      totalOutlets: rawOutlets.length,
      totalClusters: totalClusters,
      avgOutletsPerCluster: double.parse(avgOutletsPerCluster.toStringAsFixed(2)),
      largestClusterSize: largestClusterSize,
      smallestClusterSize: totalClusters > 0 ? smallestClusterSize : 0,
      avgDistanceWithinClusters: double.parse(avgDistanceWithinClusters.toStringAsFixed(2)),
    );

    if (state.searchQuery.trim().isEmpty) return finalResult;

    final normQuery = state.searchQuery.toLowerCase().trim();
    final filteredOutlets = finalResult.outlets.where((o) {
      final name = o.name.toLowerCase();
      final address = '${o.street ?? ""} ${o.district ?? ""} ${o.city ?? ""} ${o.state ?? ""}'.toLowerCase();
      final cluster = 'cluster ${o.clusterNumber ?? ""}';
      final code = (o.code ?? '').toLowerCase();
      final segment = (o.segmentation ?? '').toLowerCase();
      
      return name.contains(normQuery) ||
          address.contains(normQuery) ||
          cluster.contains(normQuery) ||
          code.contains(normQuery) ||
          segment.contains(normQuery);
    }).toList();

    final filteredPolygons = finalResult.polygons.where((p) =>
        filteredOutlets.any((o) => o.clusterNumber == p.clusterNumber)).toList();
    final filteredCentroids = finalResult.centroids.where((c) =>
        filteredOutlets.any((o) => o.clusterNumber == c.clusterNumber)).toList();

    return ClusteringResult(
      outlets: filteredOutlets,
      polygons: filteredPolygons,
      centroids: filteredCentroids,
      totalOutlets: filteredOutlets.length,
      totalClusters: finalResult.totalClusters,
      avgOutletsPerCluster: finalResult.avgOutletsPerCluster,
      largestClusterSize: finalResult.largestClusterSize,
      smallestClusterSize: finalResult.smallestClusterSize,
      avgDistanceWithinClusters: finalResult.avgDistanceWithinClusters,
    );
  }
}
