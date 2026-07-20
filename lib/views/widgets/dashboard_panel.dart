import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../bloc/outlet_bloc.dart';
import '../../bloc/outlet_event.dart';
import '../../bloc/outlet_state.dart';

class DashboardPanelWidget extends StatelessWidget {
  const DashboardPanelWidget({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return BlocBuilder<OutletBloc, OutletState>(
      builder: (context, state) {
        final radiusInMeters = state.radius;

        return Card(
          color: isDark ? const Color(0xFF131A26) : theme.cardColor,
          elevation: 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: isDark ? const Color(0xFF1E293B) : theme.dividerColor.withOpacity(0.08),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Clustering Config & KPIs',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 16),

                // Radius Slider Control
                Text(
                  'Snapping Threshold: ${radiusInMeters.round()} meters',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Maximum distance allowed between points to form a cluster.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withOpacity(0.6),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Text('20m', style: TextStyle(fontSize: 12)),
                    Expanded(
                      child: SliderTheme(
                        data: theme.sliderTheme.copyWith(
                          activeTrackColor: theme.colorScheme.primary,
                          inactiveTrackColor: theme.colorScheme.primary.withOpacity(0.12),
                          thumbColor: theme.colorScheme.primary,
                          overlayColor: theme.colorScheme.primary.withOpacity(0.12),
                          valueIndicatorColor: theme.colorScheme.primary,
                          valueIndicatorTextStyle: const TextStyle(color: Colors.white),
                        ),
                        child: Slider(
                          value: radiusInMeters,
                          min: 20.0,
                          max: 1000.0,
                          divisions: 98, // snaps of 10m
                          label: '${radiusInMeters.round()}m',
                          onChanged: state.selectedBatchId == null
                              ? null
                              : (val) {
                                  context.read<OutletBloc>().add(UpdateRadius(val));
                                },
                        ),
                      ),
                    ),
                    const Text('1000m', style: TextStyle(fontSize: 12)),
                  ],
                ),
                const SizedBox(height: 20),

                // Statistics Grid Layout
                Text(
                  'Cluster Statistics',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                GridView.count(
                  crossAxisCount: 2,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  childAspectRatio: 1.6,
                  children: [
                    _buildStatCard(
                      context,
                      'Total Outlets',
                      '${state.totalOutlets}',
                      Icons.storefront_rounded,
                      Colors.blue,
                    ),
                    _buildStatCard(
                      context,
                      'Total Clusters',
                      '${state.totalClusters}',
                      Icons.bubble_chart_rounded,
                      Colors.purple,
                    ),
                    _buildStatCard(
                      context,
                      'Avg Size',
                      '${state.avgOutletsPerCluster}',
                      Icons.analytics_rounded,
                      Colors.orange,
                    ),
                    _buildStatCard(
                      context,
                      'Largest Cluster',
                      '${state.largestClusterSize}',
                      Icons.groups_rounded,
                      Colors.teal,
                    ),
                    _buildStatCard(
                      context,
                      'Smallest Cluster',
                      '${state.smallestClusterSize}',
                      Icons.person_rounded,
                      Colors.indigo,
                    ),
                    _buildStatCard(
                      context,
                      'Avg Distance',
                      '${state.avgDistanceWithinClusters.round()}m',
                      Icons.straighten_rounded,
                      Colors.red,
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildStatCard(
    BuildContext context,
    String label,
    String value,
    IconData icon,
    Color color,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B).withOpacity(0.4) : theme.cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : theme.dividerColor.withOpacity(0.08),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withOpacity(0.6),
                    fontSize: 11,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
              letterSpacing: -0.5,
            ),
          ),
        ],
      ),
    );
  }
}
