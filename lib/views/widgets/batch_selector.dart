import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../bloc/outlet_bloc.dart';
import '../../bloc/outlet_event.dart';
import '../../bloc/outlet_state.dart';
import '../../models/outlet.dart';

class BatchSelectorWidget extends StatelessWidget {
  const BatchSelectorWidget({super.key});

  void _showManageBatchesDialog(BuildContext context, List<ImportBatch> batches) {
    showDialog(
      context: context,
      builder: (context) {
        final theme = Theme.of(context);
        return AlertDialog(
          title: const Text('Manage Batches'),
          content: SizedBox(
            width: 400,
            height: 300,
            child: batches.isEmpty
                ? const Center(child: Text('No batches uploaded yet.'))
                : ListView.separated(
                    itemCount: batches.length,
                    separatorBuilder: (context, index) => const Divider(),
                    itemBuilder: (context, index) {
                      final batch = batches[index];
                      final dateStr = DateFormat('yyyy-MM-dd HH:mm').format(batch.createdAt);

                      return ListTile(
                        title: Text(
                          batch.name,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text('$dateStr • ${batch.outletCount} outlets'),
                        trailing: IconButton(
                          icon: Icon(Icons.delete_outline_rounded, color: theme.colorScheme.error),
                          onPressed: () {
                            // Confirm deletion
                            showDialog(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: const Text('Delete Batch'),
                                content: Text('Are you sure you want to delete "${batch.name}"? This will delete all associated outlets.'),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx),
                                    child: const Text('Cancel'),
                                  ),
                                  ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: theme.colorScheme.error,
                                      foregroundColor: Colors.white,
                                    ),
                                    onPressed: () {
                                      // Dispatch deletion and pop confirm dialog
                                      context.read<OutletBloc>().add(DeleteBatch(batch.id));
                                      Navigator.pop(ctx);
                                      // Close parent manager dialog if final batch deleted
                                      if (batches.length == 1) {
                                        Navigator.pop(context);
                                      }
                                    },
                                    child: const Text('Delete'),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return BlocBuilder<OutletBloc, OutletState>(
      builder: (context, state) {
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
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Select Active Batch',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface.withOpacity(0.6),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      state.isLoading
                          ? const SizedBox(
                              height: 48,
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                ),
                              ),
                            )
                          : DropdownButtonFormField<String>(
                              value: state.selectedBatchId,
                              hint: const Text('Select an imported batch...'),
                              isExpanded: true,
                              decoration: const InputDecoration(
                                isDense: true,
                                contentPadding: EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.all(Radius.circular(10)),
                                ),
                              ),
                              items: state.batches.map((batch) {
                                final dateStr = DateFormat('MM-dd HH:mm').format(batch.createdAt);
                                return DropdownMenuItem<String>(
                                  value: batch.id,
                                  child: Text(
                                    '${batch.name} ($dateStr • ${batch.outletCount} pts)',
                                    style: const TextStyle(fontSize: 14),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                );
                              }).toList(),
                              onChanged: (value) {
                                context.read<OutletBloc>().add(SelectBatch(value));
                              },
                            ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 18),
                    IconButton(
                      icon: const Icon(Icons.settings_outlined),
                      tooltip: 'Manage Batches',
                      onPressed: () => _showManageBatchesDialog(context, state.batches),
                      style: IconButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: BorderSide(color: theme.dividerColor.withOpacity(0.2)),
                        ),
                        padding: const EdgeInsets.all(12),
                      ),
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
}
