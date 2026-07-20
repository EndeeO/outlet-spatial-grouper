import 'dart:ui';
import 'dart:ui' as ui show Image, ImageByteFormat, PictureRecorder, Canvas;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../bloc/outlet_bloc.dart';
import '../../bloc/outlet_event.dart';
import '../../bloc/outlet_state.dart';
import '../../models/outlet.dart';
import '../../services/dbscan.dart';

class MapViewWidget extends StatefulWidget {
  static final GlobalKey mapKey = GlobalKey(debugLabel: 'outlet_map_key');

  const MapViewWidget({super.key});

  @override
  State<MapViewWidget> createState() => _MapViewWidgetState();
}

class _MapViewWidgetState extends State<MapViewWidget> {
  GoogleMapController? _mapController;
  String? _previousBatchId;
  int? _previousOutletCount;
  String? _previousSelectedOutletId;
  final Map<String, BitmapDescriptor> _centroidIconsCache = {};
  final Set<String> _loadingCentroidIcons = {};

  Future<void> _loadCentroidIconForCluster(int clusterNum, double size) async {
    final cacheKey = '${clusterNum}_${size.toInt()}';
    if (_loadingCentroidIcons.contains(cacheKey)) return;
    _loadingCentroidIcons.add(cacheKey);

    final hue = _getHueForCluster(clusterNum);
    final color = HSLColor.fromAHSL(1.0, hue, 0.8, 0.45).toColor();
    final icon = await _createCentroidIconBytes(color, size);
    
    if (mounted) {
      setState(() {
        _centroidIconsCache[cacheKey] = icon;
      });
    }
  }

  Future<BitmapDescriptor> _createCentroidIconBytes(Color clusterColor, double size) async {
    final ui.PictureRecorder pictureRecorder = ui.PictureRecorder();
    final ui.Canvas canvas = ui.Canvas(pictureRecorder);
    
    final double center = size / 2;
    final double ringRadius = size * 0.35;
    final double strokeWidth = size * 0.045;
    final double innerRadius = size * 0.09;
    final double lineLength = size * 0.25;
    final double lineGap = size * 0.125;
    
    // Draw outer glowing circle matching the cluster color
    final Paint glowPaint = Paint()
      ..color = clusterColor.withOpacity(0.25)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(center, center), center, glowPaint);
    
    // Draw main circle
    final Paint mainPaint = Paint()
      ..color = clusterColor
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(center, center), ringRadius, mainPaint);
    
    // Draw white border
    final Paint borderPaint = Paint()
      ..color = Colors.white
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(Offset(center, center), ringRadius, borderPaint);
    
    // Draw center crosshair target dot
    final Paint innerPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(center, center), innerRadius, innerPaint);
    
    // Draw tiny crosshair lines
    final Paint linePaint = Paint()
      ..color = Colors.white
      ..strokeWidth = strokeWidth * 0.8
      ..style = PaintingStyle.stroke;
    canvas.drawLine(Offset(center - lineLength, center), Offset(center - lineGap, center), linePaint);
    canvas.drawLine(Offset(center + lineGap, center), Offset(center + lineLength, center), linePaint);
    canvas.drawLine(Offset(center, center - lineLength), Offset(center, center - lineGap), linePaint);
    canvas.drawLine(Offset(center, center + lineGap), Offset(center, center + lineLength), linePaint);

    final ui.Image image = await pictureRecorder.endRecording().toImage(size.toInt(), size.toInt());
    final ByteData? byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) return BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueViolet);
    return BitmapDescriptor.fromBytes(byteData.buffer.asUint8List());
  }

  @override
  void dispose() {
    _mapController?.dispose();
    super.dispose();
  }

  // Parse HSL Hue from cluster number
  double _getHueForCluster(int clusterNumber) {
    const goldenAngle = 137.50776405;
    return (clusterNumber * goldenAngle) % 360;
  }

  Color _getColorForCluster(int clusterNumber, {double alpha = 1.0}) {
    final hue = _getHueForCluster(clusterNumber);
    return HSLColor.fromAHSL(alpha, hue, 0.8, 0.45).toColor();
  }

  Future<void> _fitBounds(List<Outlet> outlets, {required bool isFullscreen}) async {
    if (outlets.isEmpty || _mapController == null) return;

    double minLat = outlets.first.latitude;
    double maxLat = outlets.first.latitude;
    double minLng = outlets.first.longitude;
    double maxLng = outlets.first.longitude;

    for (final o in outlets) {
      if (o.latitude < minLat) minLat = o.latitude;
      if (o.latitude > maxLat) maxLat = o.latitude;
      if (o.longitude < minLng) minLng = o.longitude;
      if (o.longitude > maxLng) maxLng = o.longitude;
    }

    double latSpan = maxLat - minLat;
    double lngSpan = maxLng - minLng;

    // Enforce a tighter minimum span for close-up framing
    const double minSpan = 0.0006; // ~60 meters
    if (latSpan < minSpan) {
      final diff = (minSpan - latSpan) / 2;
      minLat -= diff;
      maxLat += diff;
    }
    if (lngSpan < minSpan) {
      final diff = (minSpan - lngSpan) / 2;
      minLng -= diff;
      maxLng += diff;
    }

    // Dynamic padding: ultra-tight 5% coordinate margin
    final padLat = (maxLat - minLat) * 0.05;
    final padLng = (maxLng - minLng) * 0.05;

    final bounds = LatLngBounds(
      southwest: LatLng(minLat - padLat, minLng - padLng),
      northeast: LatLng(maxLat + padLat, maxLng + padLng),
    );

    // Fit bounds extremely tightly (using 20px padding)
    await _mapController!.animateCamera(CameraUpdate.newLatLngBounds(bounds, 20));

    // Scroll shift to offset overlays in split-screen mode
    if (!isFullscreen) {
      // Positive dx scrolls camera right (moving map markers to the left, away from sidebar)
      // Positive dy scrolls camera down (moving map markers up, away from bottom HUD)
      await _mapController!.animateCamera(CameraUpdate.scrollBy(130, 40));
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<OutletBloc, OutletState>(
      listenWhen: (previous, current) {
        return previous.selectedBatchId != current.selectedBatchId ||
            previous.clusteredOutlets.length != current.clusteredOutlets.length ||
            previous.selectedOutletId != current.selectedOutletId ||
            previous.fitBoundsOutlets != current.fitBoundsOutlets;
      },
      listener: (context, state) {
        if (state.fitBoundsOutlets != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _fitBounds(state.fitBoundsOutlets!, isFullscreen: state.isFullscreenMap);
          });
          context.read<OutletBloc>().add(const ClearFitBoundsRequest());
        }

        if (state.selectedBatchId != _previousBatchId ||
            state.clusteredOutlets.length != _previousOutletCount) {
          _previousBatchId = state.selectedBatchId;
          _previousOutletCount = state.clusteredOutlets.length;
          _centroidIconsCache.clear();
          _loadingCentroidIcons.clear();
          if (state.clusteredOutlets.isNotEmpty) {
            Future.delayed(const Duration(milliseconds: 300), () {
              _fitBounds(state.clusteredOutlets, isFullscreen: state.isFullscreenMap);
            });
          }
        }

        if (state.selectedOutletId != _previousSelectedOutletId) {
          _previousSelectedOutletId = state.selectedOutletId;
          if (state.selectedOutletId != null) {
            try {
              final selected = state.clusteredOutlets.firstWhere((o) => o.id == state.selectedOutletId);
              _mapController?.animateCamera(
                CameraUpdate.newLatLngZoom(LatLng(selected.latitude, selected.longitude), 15.5),
              );
              // Programmatically trigger marker info window to show beside the pin
              Future.delayed(const Duration(milliseconds: 300), () {
                _mapController?.showMarkerInfoWindow(MarkerId('outlet_${selected.id}'));
              });
            } catch (_) {}
          }
        }
      },
      builder: (context, state) {
        final theme = Theme.of(context);
        final isDark = theme.brightness == Brightness.dark;

        final MapType mapType;
        switch (state.mapMode) {
          case 'satellite':
            mapType = MapType.satellite;
            break;
          case 'hybrid':
            mapType = MapType.hybrid;
            break;
          case 'terrain':
            mapType = MapType.terrain;
            break;
          default:
            mapType = MapType.normal;
        }

        final markers = <Marker>{};
        final polygons = <Polygon>{};

        final isAnySelected = state.selectedOutletId != null;
        final isAnyHovered = state.hoveredOutletId != null;

        // Add Outlet Markers
        for (final outlet in state.clusteredOutlets) {
          final clusterNum = outlet.clusterNumber ?? 0;
          final isSelected = state.selectedOutletId == outlet.id;
          final isHovered = state.hoveredOutletId == outlet.id;
          
          final hue = _getHueForCluster(clusterNum);

          double alpha = 1.0;
          if (isAnySelected || isAnyHovered) {
            alpha = (isSelected || isHovered) ? 1.0 : 0.4;
          }

          // Build snippet info
          final snippetParts = <String>[];
          if (outlet.code != null) snippetParts.add('Code: ${outlet.code}');
          if (outlet.segmentation != null) snippetParts.add('Segment: ${outlet.segmentation}');
          snippetParts.add('Cluster $clusterNum');

          markers.add(
            Marker(
              markerId: MarkerId('outlet_${outlet.id}'),
              position: LatLng(outlet.latitude, outlet.longitude),
              icon: BitmapDescriptor.defaultMarkerWithHue(hue),
              alpha: alpha,
              zIndex: isSelected ? 10.0 : (isHovered ? 5.0 : 1.0),
              infoWindow: InfoWindow(
                title: outlet.name,
                snippet: snippetParts.join(' • '),
              ),
              onTap: () {
                context.read<OutletBloc>().add(SelectOutlet(outlet.id));
              },
            ),
          );
        }

        // Add Centroid Markers
        if (state.showCentroids) {
          for (final centroid in state.centroids) {
            final clusterNum = centroid.clusterNumber;
            final isFocused = state.selectedClusterNumber == clusterNum;
            final size = isFocused ? 24.0 : 40.0;
            final cacheKey = '${clusterNum}_${size.toInt()}';
            
            // Check cache
            if (!_centroidIconsCache.containsKey(cacheKey)) {
              _loadCentroidIconForCluster(clusterNum, size);
            }

            markers.add(
               Marker(
                 markerId: MarkerId('centroid_$clusterNum'),
                 position: LatLng(centroid.latitude, centroid.longitude),
                 icon: _centroidIconsCache[cacheKey] ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueViolet),
                 zIndex: 8.0,
                 infoWindow: InfoWindow(
                   title: 'Cluster $clusterNum Centroid',
                   snippet: 'Lat: ${centroid.latitude.toStringAsFixed(5)}, Lng: ${centroid.longitude.toStringAsFixed(5)}',
                 ),
                 onTap: () {
                   context.read<OutletBloc>().add(SelectCluster(clusterNum));
                   final clusterOutlets = state.clusteredOutlets
                       .where((o) => o.clusterNumber == clusterNum)
                       .toList();
                   _fitBounds(clusterOutlets, isFullscreen: state.isFullscreenMap);
                 },
               ),
            );
          }
        }

        // Add Polygon Hulls
        if (state.showPolygons) {
          for (final poly in state.polygons) {
            polygons.add(
              Polygon(
                polygonId: PolygonId('polygon_${poly.clusterNumber}'),
                points: poly.coordinates,
                strokeWidth: 2,
                strokeColor: _getColorForCluster(poly.clusterNumber, alpha: 0.8),
                fillColor: _getColorForCluster(poly.clusterNumber, alpha: 0.15),
              ),
            );
          }
        }

        final initialTarget = state.clusteredOutlets.isNotEmpty
            ? LatLng(state.clusteredOutlets.first.latitude, state.clusteredOutlets.first.longitude)
            : const LatLng(0, 0);

        return Stack(
          children: [
            GoogleMap(
              key: const ValueKey('stable_google_map_key'),
              initialCameraPosition: CameraPosition(
                target: initialTarget,
                zoom: state.clusteredOutlets.isNotEmpty ? 12 : 2,
              ),
              mapType: mapType,
              markers: markers,
              polygons: polygons,
              onMapCreated: (controller) {
                _mapController = controller;
                if (state.clusteredOutlets.isNotEmpty) {
                  _fitBounds(state.clusteredOutlets, isFullscreen: state.isFullscreenMap);
                }
              },
              onTap: (_) {
                context.read<OutletBloc>().add(const SelectOutlet(null));
                context.read<OutletBloc>().add(const SelectCluster(null));
                if (state.clusteredOutlets.isNotEmpty) {
                  _fitBounds(state.clusteredOutlets, isFullscreen: state.isFullscreenMap);
                }
              },
            ),
            // Map Option Overlays (Floating Controls)
            Positioned(
              right: 16,
              top: 16,
              child: Card(
                color: Theme.of(context).cardColor.withOpacity(0.9),
                elevation: 4,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _MapOptionButton(
                        icon: Icons.map,
                        tooltip: 'Roadmap View',
                        isSelected: state.mapMode == 'roadmap',
                        onPressed: () => context.read<OutletBloc>().add(
                              const UpdateMapOptions(mapMode: 'roadmap'),
                            ),
                      ),
                      _MapOptionButton(
                        icon: Icons.satellite_alt,
                        tooltip: 'Satellite View',
                        isSelected: state.mapMode == 'satellite',
                        onPressed: () => context.read<OutletBloc>().add(
                              const UpdateMapOptions(mapMode: 'satellite'),
                            ),
                      ),
                      const SizedBox(width: 4),
                      Container(
                        height: 24,
                        width: 1,
                        color: Theme.of(context).dividerColor,
                      ),
                      const SizedBox(width: 4),
                      _MapOptionButton(
                        icon: Icons.center_focus_strong,
                        tooltip: 'Toggle Centroids',
                        isSelected: state.showCentroids,
                        onPressed: () => context.read<OutletBloc>().add(
                              UpdateMapOptions(showCentroids: !state.showCentroids),
                            ),
                      ),
                      _MapOptionButton(
                        icon: Icons.hexagon_outlined,
                        tooltip: 'Toggle Polygons (Hulls)',
                        isSelected: state.showPolygons,
                        onPressed: () => context.read<OutletBloc>().add(
                              UpdateMapOptions(showPolygons: !state.showPolygons),
                            ),
                      ),
                      const SizedBox(width: 4),
                      Container(
                        height: 24,
                        width: 1,
                        color: Theme.of(context).dividerColor,
                      ),
                      const SizedBox(width: 4),
                      _MapOptionButton(
                        icon: state.isFullscreenMap ? Icons.fullscreen_exit : Icons.fullscreen,
                        tooltip: state.isFullscreenMap ? 'Exit Fullscreen' : 'Maximize Map',
                        isSelected: state.isFullscreenMap,
                        onPressed: () => context.read<OutletBloc>().add(
                              const ToggleFullscreenMap(),
                            ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Floating Clusters Sidebar Card (expandable list)
            if (state.selectedBatchId != null && state.clusteredOutlets.isNotEmpty)
              Positioned(
                top: 80,
                bottom: 16,
                right: 16,
                width: 320,
                child: FloatingClustersCard(
                  clusteredGroups: () {
                    final rawGroups = <int, List<Outlet>>{};
                    for (final o in state.clusteredOutlets) {
                      if (o.clusterNumber != null) {
                        rawGroups.putIfAbsent(o.clusterNumber!, () => []).add(o);
                      }
                    }
                    
                    final sortedGroups = rawGroups.entries.toList()
                      ..sort((a, b) => a.key.compareTo(b.key));
                      
                    final list = <MapEntry<int, List<Outlet>>>[];
                    for (final entry in sortedGroups) {
                      if (entry.value.length > 1) {
                        list.add(entry);
                      }
                    }
                    return list;
                  }(),
                  isolatedOutlets: () {
                    final list = <Outlet>[];
                    final rawGroups = <int, List<Outlet>>{};
                    for (final o in state.clusteredOutlets) {
                      if (o.clusterNumber == null) {
                        list.add(o);
                      } else {
                        rawGroups.putIfAbsent(o.clusterNumber!, () => []).add(o);
                      }
                    }
                    for (final groupList in rawGroups.values) {
                      if (groupList.length == 1) {
                        list.addAll(groupList);
                      }
                    }
                    return list;
                  }(),
                  selectedOutletId: state.selectedOutletId,
                  hoveredOutletId: state.hoveredOutletId,
                  selectedClusterNumber: state.selectedClusterNumber,
                  onOutletHover: (id) => context.read<OutletBloc>().add(HoverOutlet(id)),
                  onOutletTap: (outlet) {
                    context.read<OutletBloc>().add(SelectOutlet(outlet.id));
                  },
                  onClusterExpand: (clusterOutlets, isExpanded) {
                    if (isExpanded && clusterOutlets.isNotEmpty) {
                      final isIso = clusterOutlets.first.clusterNumber == null;
                      final clusterNum = isIso ? -1 : clusterOutlets.first.clusterNumber;
                      context.read<OutletBloc>().add(SelectCluster(clusterNum));
                    } else {
                      context.read<OutletBloc>().add(const SelectCluster(null));
                    }
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (isExpanded) {
                        _fitBounds(clusterOutlets, isFullscreen: state.isFullscreenMap);
                      } else {
                        if (state.clusteredOutlets.isNotEmpty) {
                          _fitBounds(state.clusteredOutlets, isFullscreen: state.isFullscreenMap);
                        }
                      }
                    });
                  },
                ),
              ),

            // Selected Outlet Details Overlay HUD (bottom-left)
            if (state.selectedOutletId != null)
              Positioned(
                left: 16,
                bottom: 16,
                width: 320,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.2),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                      child: Container(
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xCC1E293B) : Colors.white.withOpacity(0.85),
                          border: Border.all(
                            color: isDark ? const Color(0xFF334155).withOpacity(0.5) : Colors.grey.shade300.withOpacity(0.5),
                          ),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: () {
                            try {
                              final selected = state.clusteredOutlets.firstWhere((o) => o.id == state.selectedOutletId);
                              
                              final existingClusters = state.clusteredOutlets
                                  .map((o) => o.clusterNumber)
                                  .where((c) => c != null)
                                  .cast<int>()
                                  .toSet()
                                  .toList();
                              existingClusters.sort();

                              final dropdownItems = <DropdownMenuItem<int?>>[
                                const DropdownMenuItem<int?>(
                                  value: null,
                                  child: Text('Isolated (None)'),
                                ),
                              ];
                              for (final c in existingClusters) {
                                dropdownItems.add(DropdownMenuItem<int?>(
                                  value: c,
                                  child: Text('Cluster $c'),
                                ));
                              }
                              if (selected.clusterNumber != null && !existingClusters.contains(selected.clusterNumber)) {
                                dropdownItems.add(DropdownMenuItem<int?>(
                                  value: selected.clusterNumber,
                                  child: Text('Cluster ${selected.clusterNumber}'),
                                ));
                              }
                              final newClusterVal = existingClusters.isNotEmpty ? existingClusters.last + 1 : 1;
                              if (selected.clusterNumber != newClusterVal) {
                                dropdownItems.add(DropdownMenuItem<int?>(
                                  value: newClusterVal,
                                  child: const Text('+ New Cluster'),
                                ));
                              }

                              return [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        selected.name,
                                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.close, size: 16),
                                      onPressed: () {
                                        context.read<OutletBloc>().add(const SelectOutlet(null));
                                      },
                                      constraints: const BoxConstraints(),
                                      padding: EdgeInsets.zero,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                if (selected.code != null) ...[
                                  _buildDetailRow(context, Icons.qr_code_rounded, 'Code', selected.code!),
                                ],
                                if (selected.segmentation != null) ...[
                                  _buildDetailRow(context, Icons.label_important_outline_rounded, 'Segmentation', selected.segmentation!),
                                ],
                                if (selected.type != null) ...[
                                  _buildDetailRow(context, Icons.category_outlined, 'Channel Type', selected.type!),
                                ],
                                if (selected.contactPerson != null) ...[
                                  _buildDetailRow(context, Icons.person_outline_rounded, 'Contact Person', selected.contactPerson!),
                                ],
                                if (selected.phone != null) ...[
                                  _buildDetailRow(context, Icons.phone_android_rounded, 'Phone Number', selected.phone!),
                                ],
                                const SizedBox(height: 4),
                                Divider(height: 1, color: isDark ? const Color(0xFF334155) : Colors.grey.shade200),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    const Icon(Icons.edit_location_alt_outlined, size: 14, color: Colors.deepPurple),
                                    const SizedBox(width: 6),
                                    Text(
                                      'Cluster Override:',
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 10,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: DropdownButtonHideUnderline(
                                        child: DropdownButton<int?>(
                                          value: selected.clusterNumber,
                                          isDense: true,
                                          dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                                          style: theme.textTheme.bodySmall?.copyWith(
                                            fontWeight: FontWeight.bold,
                                            color: theme.colorScheme.onSurface,
                                            fontSize: 11,
                                          ),
                                          icon: const Icon(Icons.arrow_drop_down, size: 16),
                                          onChanged: (newVal) {
                                            context.read<OutletBloc>().add(
                                              OverrideOutletCluster(
                                                outletId: selected.id,
                                                newClusterNumber: newVal,
                                              ),
                                            );
                                          },
                                          items: dropdownItems,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Divider(height: 1, color: isDark ? const Color(0xFF334155) : Colors.grey.shade200),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Icon(Icons.location_on_outlined, size: 14, color: theme.colorScheme.primary),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        '${selected.street ?? "No address"}, ${selected.city ?? ""}',
                                        style: theme.textTheme.bodySmall?.copyWith(
                                          color: theme.colorScheme.onSurface.withOpacity(0.7),
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ];
                            } catch (_) {
                              return <Widget>[];
                            }
                          }(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildDetailRow(BuildContext context, IconData icon, String label, String value) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Icon(icon, size: 14, color: theme.colorScheme.onSurface.withOpacity(0.5)),
          const SizedBox(width: 6),
          Text(
            '$label: ',
            style: TextStyle(fontSize: 11, color: theme.colorScheme.onSurface.withOpacity(0.5)),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _MapOptionButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool isSelected;
  final VoidCallback onPressed;

  const _MapOptionButton({
    required this.icon,
    required this.tooltip,
    required this.isSelected,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: tooltip,
      child: IconButton(
        icon: Icon(icon),
        color: isSelected ? theme.colorScheme.primary : theme.colorScheme.onSurface.withOpacity(0.6),
        onPressed: onPressed,
        iconSize: 20,
        constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
        padding: EdgeInsets.zero,
      ),
    );
  }
}

class FloatingClustersCard extends StatelessWidget {
  final List<MapEntry<int, List<Outlet>>> clusteredGroups;
  final List<Outlet> isolatedOutlets;
  final String? selectedOutletId;
  final String? hoveredOutletId;
  final int? selectedClusterNumber;
  final Function(String?) onOutletHover;
  final Function(Outlet) onOutletTap;
  final Function(List<Outlet> outlets, bool isExpanded) onClusterExpand;

  const FloatingClustersCard({
    super.key,
    required this.clusteredGroups,
    required this.isolatedOutlets,
    required this.selectedOutletId,
    required this.hoveredOutletId,
    required this.selectedClusterNumber,
    required this.onOutletHover,
    required this.onOutletTap,
    required this.onClusterExpand,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.2),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(
            decoration: BoxDecoration(
              color: isDark ? const Color(0xCC1E293B) : Colors.white.withOpacity(0.85),
              border: Border.all(
                color: isDark ? const Color(0xFF334155).withOpacity(0.5) : Colors.grey.shade300.withOpacity(0.5),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Icon(Icons.layers_outlined, color: theme.colorScheme.primary, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        'Clusters List',
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${clusteredGroups.length + (isolatedOutlets.isNotEmpty ? 1 : 0)} Clusters',
                          style: TextStyle(
                            fontSize: 11,
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: isDark ? const Color(0xFF334155) : Colors.grey.shade200),
                
                // Group List
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    children: [
                      ...clusteredGroups.map((entry) {
                        final clusterNum = entry.key;
                        final outlets = entry.value;
                        return _ClusterExpansionTile(
                          title: 'Cluster $clusterNum',
                          outlets: outlets,
                          groupColor: outlets.first.clusterColor,
                          selectedOutletId: selectedOutletId,
                          hoveredOutletId: hoveredOutletId,
                          onOutletHover: onOutletHover,
                          onOutletTap: onOutletTap,
                          onExpansionChanged: onClusterExpand,
                          isExpanded: selectedClusterNumber == clusterNum,
                        );
                      }),
                      
                      if (isolatedOutlets.isNotEmpty)
                        _ClusterExpansionTile(
                          title: 'Isolated Outlets',
                          outlets: isolatedOutlets,
                          groupColor: 'hsl(265, 80%, 45%)', // nice violet accent for isolated
                          selectedOutletId: selectedOutletId,
                          hoveredOutletId: hoveredOutletId,
                          onOutletHover: onOutletHover,
                          onOutletTap: onOutletTap,
                          onExpansionChanged: onClusterExpand,
                          isExpanded: selectedClusterNumber == -1,
                          isIsolated: true,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ClusterExpansionTile extends StatefulWidget {
  final String title;
  final List<Outlet> outlets;
  final String? groupColor;
  final String? selectedOutletId;
  final String? hoveredOutletId;
  final Function(String?) onOutletHover;
  final Function(Outlet) onOutletTap;
  final Function(List<Outlet> outlets, bool isExpanded) onExpansionChanged;
  final bool isExpanded;
  final bool isIsolated;

  const _ClusterExpansionTile({
    required this.title,
    required this.outlets,
    required this.groupColor,
    required this.selectedOutletId,
    required this.hoveredOutletId,
    required this.onOutletHover,
    required this.onOutletTap,
    required this.onExpansionChanged,
    required this.isExpanded,
    this.isIsolated = false,
  });

  @override
  State<_ClusterExpansionTile> createState() => _ClusterExpansionTileState();
}

class _ClusterExpansionTileState extends State<_ClusterExpansionTile> with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<double> _heightFactor;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      duration: const Duration(milliseconds: 200),
      vsync: this,
    );
    _heightFactor = _animController.drive(CurveTween(curve: Curves.easeIn));
    
    if (widget.isExpanded) {
      _animController.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(covariant _ClusterExpansionTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isExpanded != oldWidget.isExpanded) {
      if (widget.isExpanded) {
        _animController.forward();
      } else {
        _animController.reverse();
      }
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  void _toggleExpanded() {
    widget.onExpansionChanged(widget.outlets, !widget.isExpanded);
  }

  Color _parseHexColor(String? hexString) {
    if (hexString == null || hexString.isEmpty) return Colors.grey;
    if (hexString.startsWith('hsl')) {
      try {
        final matches = RegExp(r'hsl\((\d+),\s*(\d+)%,\s*(\d+)%\)').firstMatch(hexString);
        if (matches != null) {
          final h = double.parse(matches.group(1)!);
          final s = double.parse(matches.group(2)!) / 100;
          final l = double.parse(matches.group(3)!) / 100;
          return HSLColor.fromAHSL(1.0, h, s, l).toColor();
        }
      } catch (_) {}
    }
    var hex = hexString.replaceAll('#', '');
    if (hex.length == 6) hex = 'FF$hex';
    return Color(int.parse(hex, radix: 16));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final color = _parseHexColor(widget.groupColor);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: _toggleExpanded,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: color.withOpacity(0.4),
                        blurRadius: 4,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.title,
                    style: TextStyle(
                      fontWeight: widget.isExpanded ? FontWeight.bold : FontWeight.normal,
                      fontSize: 13,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF334155) : Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${widget.outlets.length}',
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(width: 8),
                AnimatedRotation(
                  turns: widget.isExpanded ? 0.5 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: const Icon(Icons.expand_more, size: 16),
                ),
              ],
            ),
          ),
        ),
        AnimatedBuilder(
          animation: _animController.view,
          builder: (context, child) {
            return SizeTransition(
              sizeFactor: _heightFactor,
              child: child,
            );
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: widget.outlets.map((outlet) {
              final isHovered = widget.hoveredOutletId == outlet.id;
              final isSelected = widget.selectedOutletId == outlet.id;
              final itemBgColor = isSelected
                  ? theme.colorScheme.primary.withOpacity(0.15)
                  : (isHovered ? theme.colorScheme.primary.withOpacity(0.08) : Colors.transparent);

              return MouseRegion(
                onEnter: (_) => widget.onOutletHover(outlet.id),
                onExit: (_) => widget.onOutletHover(null),
                child: InkWell(
                  onTap: () => widget.onOutletTap(outlet),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(40, 8, 16, 8),
                    color: itemBgColor,
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                outlet.name,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                  color: isSelected ? theme.colorScheme.primary : theme.textTheme.bodyMedium?.color,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (outlet.street != null && outlet.street!.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  outlet.street!,
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: theme.textTheme.bodySmall?.color?.withOpacity(0.6),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (outlet.distanceFromCentroid != null && !widget.isIsolated) ...[
                          const SizedBox(width: 8),
                          Text(
                            '${outlet.distanceFromCentroid}m',
                            style: TextStyle(
                              fontSize: 10,
                              color: theme.textTheme.bodySmall?.color?.withOpacity(0.5),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        Divider(height: 1, color: isDark ? const Color(0xFF1E293B) : Colors.grey.shade100),
      ],
    );
  }
}
