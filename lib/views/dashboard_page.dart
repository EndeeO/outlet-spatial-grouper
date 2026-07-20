import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../bloc/outlet_bloc.dart';
import '../bloc/outlet_event.dart';
import '../bloc/outlet_state.dart';
import 'widgets/batch_selector.dart';
import 'widgets/dashboard_panel.dart';
import 'widgets/map_view.dart';
import 'widgets/outlets_table.dart';
import 'widgets/upload_card.dart';

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Row(
          children: [
            Icon(
              Icons.explore_rounded,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Text(
              'Outlet Spatial Grouper',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withOpacity(0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'v1.0.0 (BLoC)',
                style: TextStyle(
                  fontSize: 10,
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        actions: [
          BlocBuilder<OutletBloc, OutletState>(
            builder: (context, state) {
              final isConnected = state.isCloudConnected;
              final badgeColor = isConnected ? Colors.green : Colors.amber.shade700;
              return Container(
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isConnected ? Colors.green.withOpacity(0.1) : Colors.amber.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isConnected ? Colors.green.withOpacity(0.3) : Colors.amber.withOpacity(0.3),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: isConnected ? Colors.green : Colors.amber,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: (isConnected ? Colors.green : Colors.amber).withOpacity(0.4),
                            blurRadius: 4,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      isConnected ? 'Cloud Connected' : 'Local Mode',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: badgeColor,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(width: 12),
          BlocBuilder<OutletBloc, OutletState>(
            builder: (context, state) {
              final isLight = state.themeMode == 'light';
              return IconButton(
                icon: Icon(isLight ? Icons.dark_mode_rounded : Icons.light_mode_rounded),
                onPressed: () => context.read<OutletBloc>().add(const ToggleTheme()),
                tooltip: 'Toggle Theme Mode',
              );
            },
          ),
          const SizedBox(width: 8),
        ],
        elevation: 0,
        backgroundColor: Colors.transparent,
      ),
      body: BlocBuilder<OutletBloc, OutletState>(
        builder: (context, state) {
          return LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth > 900;

              if (isWide) {
                // Desktop Split Layout (Side-by-Side)
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Left Panel: Control Center (only shown if not fullscreen map)
                    if (!state.isFullscreenMap)
                      SizedBox(
                        width: 400,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(16, 0, 8, 16),
                          child: Column(
                            children: const [
                              UploadCardWidget(),
                              SizedBox(height: 16),
                              BatchSelectorWidget(),
                              SizedBox(height: 16),
                              DashboardPanelWidget(),
                            ],
                          ),
                        ),
                      )
                    else
                      const SizedBox.shrink(),
                    
                    // Right Panel: Interactive Maps & Data Visualizer
                    Expanded(
                      child: Padding(
                        padding: state.isFullscreenMap
                            ? const EdgeInsets.fromLTRB(16, 0, 16, 16)
                            : const EdgeInsets.fromLTRB(8, 0, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Map visualizer occupies most vertical space
                            Expanded(
                              flex: 3,
                              child: ClipRRect(
                                borderRadius: const BorderRadius.all(Radius.circular(16)),
                                child: MapViewWidget(key: MapViewWidget.mapKey),
                              ),
                            ),
                            if (!state.isFullscreenMap) ...[
                              const SizedBox(height: 16),
                              // Data table occupies bottom portion
                              const Expanded(
                                flex: 2,
                                child: OutletsTableWidget(),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              } else {
                // Mobile Stacked Layout (Vertical list)
                if (state.isFullscreenMap) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: SizedBox(
                      height: MediaQuery.of(context).size.height -
                          AppBar().preferredSize.height -
                          MediaQuery.of(context).padding.top -
                          16,
                      child: ClipRRect(
                        borderRadius: const BorderRadius.all(Radius.circular(16)),
                        child: MapViewWidget(key: MapViewWidget.mapKey),
                      ),
                    ),
                  );
                }

                return SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Column(
                    children: [
                      const UploadCardWidget(),
                      const SizedBox(height: 16),
                      const BatchSelectorWidget(),
                      const SizedBox(height: 16),
                      const DashboardPanelWidget(),
                      const SizedBox(height: 16),
                      // Map gets fixed aspect ratio
                      SizedBox(
                        height: 350,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: MapViewWidget(key: MapViewWidget.mapKey),
                        ),
                      ),
                      const SizedBox(height: 16),
                      // Table gets fixed height
                      const SizedBox(
                        height: 400,
                        child: OutletsTableWidget(),
                      ),
                      const SizedBox(height: 16),
                    ],
                  ),
                );
              }
            },
          );
        },
      ),
    );
  }
}
