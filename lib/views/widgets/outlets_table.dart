import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../bloc/outlet_bloc.dart';
import '../../bloc/outlet_event.dart';
import '../../bloc/outlet_state.dart';
import '../../models/outlet.dart';
import '../../services/excel_service.dart';
import '../../services/download_service.dart';

class OutletsTableWidget extends StatefulWidget {
  const OutletsTableWidget({super.key});

  @override
  State<OutletsTableWidget> createState() => _OutletsTableWidgetState();
}

class _OutletsTableWidgetState extends State<OutletsTableWidget> {
  final TextEditingController _searchController = TextEditingController();
  final ExcelService _excelService = ExcelService();
  
  String _searchQuery = '';
  int _sortColumnIndex = 1; // Default to Outlet Name
  bool _sortAscending = true;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    context.read<OutletBloc>().add(UpdateSearchQuery(query));
  }

  void _triggerCsvExport(BuildContext context, List<Outlet> outlets, String batchName) {
    final csvContent = _excelService.exportClusteredCsv(outlets);
    final bytes = utf8.encode(csvContent);
    downloadFile(bytes, '$batchName-clustered.csv');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Exported CSV for batch "$batchName"')),
    );
  }

  // Safe file export triggers
  void _triggerExport(BuildContext context, List<Outlet> outlets, String batchName) {
    final bytes = _excelService.exportClusteredExcel(outlets);
    if (bytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to generate Excel file')),
      );
      return;
    }

    downloadFile(bytes, '$batchName-clustered.xlsx');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Exported Excel for batch "$batchName"')),
    );
  }

  List<Outlet> _getFilteredAndSortedOutlets(List<Outlet> outlets) {
    // 1. Sort (no local filter needed, outlets is already filtered by BLoC)
    final list = List<Outlet>.from(outlets);
    list.sort((a, b) {
      int compareResult = 0;
      switch (_sortColumnIndex) {
        case 0: // Cluster Number
          final cA = a.clusterNumber ?? 999999;
          final cB = b.clusterNumber ?? 999999;
          compareResult = cA.compareTo(cB);
          break;
        case 1: // Name
          compareResult = a.name.compareTo(b.name);
          break;
        case 2: // Distance
          final dA = a.distanceFromCentroid ?? 0.0;
          final dB = b.distanceFromCentroid ?? 0.0;
          compareResult = dA.compareTo(dB);
          break;
        case 3: // Address
          final addrA = '${a.street ?? ""} ${a.city ?? ""}';
          final addrB = '${b.street ?? ""} ${b.city ?? ""}';
          compareResult = addrA.compareTo(addrB);
          break;
      }
      return _sortAscending ? compareResult : -compareResult;
    });

    return list;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return BlocBuilder<OutletBloc, OutletState>(
      builder: (context, state) {
        if (state.selectedBatchId == null) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.table_chart_outlined,
                  size: 64,
                  color: theme.colorScheme.onSurface.withOpacity(0.2),
                ),
                const SizedBox(height: 16),
                Text(
                  'Select a batch to inspect outlet points',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.onSurface.withOpacity(0.5),
                  ),
                ),
              ],
            ),
          );
        }

        // Synchronize search text field controller with BLoC state
        final blocQuery = state.searchQuery;
        if (_searchController.text != blocQuery) {
          _searchController.text = blocQuery;
          _searchController.selection = TextSelection.fromPosition(
            TextPosition(offset: blocQuery.length),
          );
          _searchQuery = blocQuery.toLowerCase();
        }

        final filteredOutlets = _getFilteredAndSortedOutlets(state.clusteredOutlets);

        // Fetch selected batch name
        final batchName = state.batches
            .firstWhere((b) => b.id == state.selectedBatchId,
                orElse: () => ImportBatch(id: '', name: 'Export', createdAt: DateTime.now()))
            .name;

        return Card(
          color: isDark ? const Color(0xFF131A26) : theme.cardColor,
          elevation: 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: isDark ? const Color(0xFF1E293B) : theme.dividerColor.withOpacity(0.08),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Search & Actions Header
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        onChanged: _onSearchChanged,
                        decoration: InputDecoration(
                          hintText: 'Search outlets by name, cluster, segmentation, or address...',
                          prefixIcon: const Icon(Icons.search, size: 20),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear, size: 18),
                                  onPressed: () {
                                    _searchController.clear();
                                    _onSearchChanged('');
                                  },
                                )
                              : null,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(vertical: 10),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    ElevatedButton.icon(
                      icon: const Icon(Icons.table_view_rounded, size: 18),
                      label: const Text('Export Excel'),
                      onPressed: () => _triggerExport(context, state.clusteredOutlets, batchName),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      icon: const Icon(Icons.insert_drive_file_outlined, size: 18),
                      label: const Text('Export CSV'),
                      onPressed: () => _triggerCsvExport(context, state.clusteredOutlets, batchName),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              // Table Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    _buildHeaderCell('Cluster', 0, width: 80),
                    _buildHeaderCell('Outlet Name', 1, isExpanded: true),
                    _buildHeaderCell('Distance', 2, width: 100),
                    _buildHeaderCell('Address', 3, isExpanded: true),
                  ],
                ),
              ),
              const Divider(height: 1),
              // Table Rows
              Expanded(
                child: filteredOutlets.isEmpty
                    ? Center(
                        child: Text(
                          _searchQuery.isEmpty
                              ? 'No outlets found in this batch'
                              : 'No matches found for search query',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurface.withOpacity(0.5),
                          ),
                        ),
                      )
                    : ListView.separated(
                        itemCount: filteredOutlets.length,
                        separatorBuilder: (context, index) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final o = filteredOutlets[index];
                          final isSelected = state.selectedOutletId == o.id;
                          final isHovered = state.hoveredOutletId == o.id;

                          // Parse cluster color HSL
                          final double hue = o.clusterNumber != null
                              ? (o.clusterNumber! * 137.50776405) % 360
                              : 0.0;
                          final clusterColor = o.clusterNumber != null
                              ? HSLColor.fromAHSL(1.0, hue, 0.8, 0.45).toColor()
                              : Colors.grey;

                          return MouseRegion(
                            onEnter: (_) => context.read<OutletBloc>().add(HoverOutlet(o.id)),
                            onExit: (_) => context.read<OutletBloc>().add(const HoverOutlet(null)),
                            child: InkWell(
                              onTap: () {
                                context.read<OutletBloc>().add(SelectOutlet(isSelected ? null : o.id));
                              },
                              child: Container(
                                color: isSelected
                                    ? theme.colorScheme.primary.withOpacity(isDark ? 0.15 : 0.08)
                                    : (isHovered
                                        ? theme.colorScheme.primary.withOpacity(isDark ? 0.05 : 0.03)
                                        : null),
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                child: Row(
                                  children: [
                                    // Cluster Chip
                                    SizedBox(
                                      width: 80,
                                      child: Align(
                                        alignment: Alignment.centerLeft,
                                        child: GestureDetector(
                                          onTap: o.clusterNumber != null
                                              ? () {
                                                  final clusterOutlets = state.clusteredOutlets
                                                      .where((out) => out.clusterNumber == o.clusterNumber)
                                                      .toList();
                                                  context.read<OutletBloc>().add(SelectCluster(o.clusterNumber));
                                                  context.read<OutletBloc>().add(FitBounds(clusterOutlets));
                                                }
                                              : null,
                                          child: MouseRegion(
                                            cursor: o.clusterNumber != null ? SystemMouseCursors.click : SystemMouseCursors.basic,
                                            child: Tooltip(
                                              message: o.clusterNumber != null ? 'Click to zoom fit Cluster ${o.clusterNumber}' : '',
                                              child: Chip(
                                                label: Text(
                                                  o.clusterNumber != null ? '${o.clusterNumber}' : 'N/A',
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 11,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                                backgroundColor: clusterColor,
                                                padding: EdgeInsets.zero,
                                                visualDensity: VisualDensity.compact,
                                                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    // Name & optional sub-tags
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            o.name,
                                            style: TextStyle(
                                              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                              color: isSelected ? theme.colorScheme.primary : null,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          if (o.code != null || o.segmentation != null) ...[
                                            const SizedBox(height: 4),
                                            Row(
                                              children: [
                                                if (o.code != null) ...[
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: theme.colorScheme.onSurface.withOpacity(0.06),
                                                      borderRadius: BorderRadius.circular(4),
                                                    ),
                                                    child: Text(
                                                      o.code!,
                                                      style: TextStyle(
                                                        fontSize: 9,
                                                        fontWeight: FontWeight.bold,
                                                        color: theme.colorScheme.onSurface.withOpacity(0.6),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                                if (o.code != null && o.segmentation != null) const SizedBox(width: 4),
                                                if (o.segmentation != null) ...[
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: theme.colorScheme.primary.withOpacity(0.12),
                                                      borderRadius: BorderRadius.circular(4),
                                                    ),
                                                    child: Text(
                                                      o.segmentation!,
                                                      style: TextStyle(
                                                        fontSize: 9,
                                                        fontWeight: FontWeight.bold,
                                                        color: theme.colorScheme.primary,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    // Distance
                                    SizedBox(
                                      width: 100,
                                      child: Text(
                                        o.distanceFromCentroid != null
                                            ? '${o.distanceFromCentroid}m'
                                            : '0.0m',
                                        style: theme.textTheme.bodyMedium?.copyWith(
                                          color: theme.colorScheme.onSurface.withOpacity(0.7),
                                        ),
                                      ),
                                    ),
                                    // Address
                                    Expanded(
                                      child: Text(
                                        '${o.street ?? ""}, ${o.city ?? ""}',
                                        style: theme.textTheme.bodyMedium?.copyWith(
                                          color: theme.colorScheme.onSurface.withOpacity(0.6),
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHeaderCell(
    String label,
    int index, {
    double? width,
    bool isExpanded = false,
  }) {
    final theme = Theme.of(context);
    final isSelected = _sortColumnIndex == index;

    final cellContent = InkWell(
      onTap: () {
        setState(() {
          if (_sortColumnIndex == index) {
            _sortAscending = !_sortAscending;
          } else {
            _sortColumnIndex = index;
            _sortAscending = true;
          }
        });
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: isSelected ? theme.colorScheme.primary : theme.colorScheme.onSurface.withOpacity(0.7),
            ),
          ),
          if (isSelected) ...[
            const SizedBox(width: 4),
            Icon(
              _sortAscending ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
              size: 14,
              color: theme.colorScheme.primary,
            ),
          ],
        ],
      ),
    );

    if (isExpanded) {
      return Expanded(child: Align(alignment: Alignment.centerLeft, child: cellContent));
    } else {
      return SizedBox(
        width: width,
        child: Align(alignment: Alignment.centerLeft, child: cellContent),
      );
    }
  }
}
