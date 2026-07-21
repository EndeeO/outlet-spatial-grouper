import 'package:flutter/foundation.dart';
import '../../models/outlet.dart';

@immutable
abstract class OutletEvent {
  const OutletEvent();
}

class LoadBatches extends OutletEvent {
  const LoadBatches();
}

class SelectBatch extends OutletEvent {
  final String? batchId;
  const SelectBatch(this.batchId);
}

class DeleteBatch extends OutletEvent {
  final String batchId;
  const DeleteBatch(this.batchId);
}

class UpdateRadius extends OutletEvent {
  final double radius;
  const UpdateRadius(this.radius);
}

class UploadExcel extends OutletEvent {
  final String fileName;
  final List<int> fileBytes;
  final List<String>? selectedSheetNames;
  final bool combineIntoSingleBatch;

  const UploadExcel({
    required this.fileName,
    required this.fileBytes,
    this.selectedSheetNames,
    this.combineIntoSingleBatch = true,
  });
}

class SelectOutlet extends OutletEvent {
  final String? outletId;
  const SelectOutlet(this.outletId);
}

class HoverOutlet extends OutletEvent {
  final String? outletId;
  const HoverOutlet(this.outletId);
}

class ToggleTheme extends OutletEvent {
  const ToggleTheme();
}

class UpdateMapOptions extends OutletEvent {
  final String? mapMode;
  final bool? showCentroids;
  final bool? showPolygons;

  const UpdateMapOptions({
    this.mapMode,
    this.showCentroids,
    this.showPolygons,
  });
}

class ClearUploadAlerts extends OutletEvent {
  const ClearUploadAlerts();
}

class ToggleFullscreenMap extends OutletEvent {
  const ToggleFullscreenMap();
}

class UpdateSearchQuery extends OutletEvent {
  final String query;
  const UpdateSearchQuery(this.query);
}

class OverrideOutletCluster extends OutletEvent {
  final String outletId;
  final int? newClusterNumber;
  const OverrideOutletCluster({required this.outletId, required this.newClusterNumber});
}

class FitBounds extends OutletEvent {
  final List<Outlet> outlets;
  const FitBounds(this.outlets);
}

class ClearFitBoundsRequest extends OutletEvent {
  const ClearFitBoundsRequest();
}

class SelectCluster extends OutletEvent {
  final int? clusterNumber;
  const SelectCluster(this.clusterNumber);
}
