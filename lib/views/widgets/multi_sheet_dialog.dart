import 'package:flutter/material.dart';

class MultiSheetSelectionResult {
  final List<String> selectedSheets;
  final bool combineIntoSingleBatch;

  MultiSheetSelectionResult({
    required this.selectedSheets,
    required this.combineIntoSingleBatch,
  });
}

class MultiSheetSelectionDialog extends StatefulWidget {
  final String fileName;
  final Map<String, int> sheetsInfo; // Map of sheet name -> data row count

  const MultiSheetSelectionDialog({
    super.key,
    required this.fileName,
    required this.sheetsInfo,
  });

  static Future<MultiSheetSelectionResult?> show(
    BuildContext context, {
    required String fileName,
    required Map<String, int> sheetsInfo,
  }) {
    return showDialog<MultiSheetSelectionResult>(
      context: context,
      barrierDismissible: false,
      builder: (context) => MultiSheetSelectionDialog(
        fileName: fileName,
        sheetsInfo: sheetsInfo,
      ),
    );
  }

  @override
  State<MultiSheetSelectionDialog> createState() => _MultiSheetSelectionDialogState();
}

class _MultiSheetSelectionDialogState extends State<MultiSheetSelectionDialog> {
  late Map<String, bool> _selectedSheets;
  bool _combineIntoSingleBatch = true;

  @override
  void initState() {
    super.initState();
    // Default to all sheets selected initially
    _selectedSheets = {
      for (final key in widget.sheetsInfo.keys) key: true,
    };
  }

  void _selectAll(bool select) {
    setState(() {
      for (final key in _selectedSheets.keys) {
        _selectedSheets[key] = select;
      }
    });
  }

  int get _selectedCount => _selectedSheets.values.where((v) => v).length;

  int get _totalSelectedRows {
    int sum = 0;
    _selectedSheets.forEach((sheet, selected) {
      if (selected) {
        sum += widget.sheetsInfo[sheet] ?? 0;
      }
    });
    return sum;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      backgroundColor: isDark ? const Color(0xFF1E293B) : theme.colorScheme.surface,
      elevation: 8,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 640),
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header Title
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.table_chart_rounded,
                    color: theme.colorScheme.primary,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Select Sheets to Import',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.fileName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface.withOpacity(0.6),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Divider(height: 1),
            const SizedBox(height: 12),

            // Select All / Deselect All Controls
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'FOUND ${widget.sheetsInfo.length} SHEETS WITH DATA',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                    color: theme.colorScheme.primary,
                  ),
                ),
                Row(
                  children: [
                    TextButton(
                      onPressed: () => _selectAll(true),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text('Select All', style: TextStyle(fontSize: 12)),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () => _selectAll(false),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text('Deselect All', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Sheet List
            Flexible(
              child: Container(
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF0F172A) : theme.colorScheme.surfaceVariant.withOpacity(0.3),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isDark ? const Color(0xFF334155) : theme.dividerColor.withOpacity(0.1),
                  ),
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  itemCount: widget.sheetsInfo.length,
                  separatorBuilder: (context, index) => Divider(
                    height: 1,
                    color: isDark ? const Color(0xFF334155).withOpacity(0.5) : theme.dividerColor.withOpacity(0.05),
                  ),
                  itemBuilder: (context, index) {
                    final sheetName = widget.sheetsInfo.keys.elementAt(index);
                    final rowCount = widget.sheetsInfo[sheetName] ?? 0;
                    final isChecked = _selectedSheets[sheetName] ?? false;

                    return CheckboxListTile(
                      value: isChecked,
                      onChanged: (val) {
                        setState(() {
                          _selectedSheets[sheetName] = val ?? false;
                        });
                      },
                      dense: true,
                      activeColor: theme.colorScheme.primary,
                      title: Text(
                        sheetName,
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                      ),
                      secondary: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '$rowCount outlets',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),

            const SizedBox(height: 16),

            // Import Mode Selector
            Text(
              'IMPORT MODE',
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
                color: theme.colorScheme.onSurface.withOpacity(0.5),
              ),
            ),
            const SizedBox(height: 6),
            Container(
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF0F172A) : theme.colorScheme.surfaceVariant.withOpacity(0.2),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark ? const Color(0xFF334155) : theme.dividerColor.withOpacity(0.1),
                ),
              ),
              child: Column(
                children: [
                  RadioListTile<bool>(
                    value: true,
                    groupValue: _combineIntoSingleBatch,
                    onChanged: (val) {
                      if (val != null) setState(() => _combineIntoSingleBatch = val);
                    },
                    dense: true,
                    activeColor: theme.colorScheme.primary,
                    title: const Text(
                      'Combine into single batch',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    subtitle: Text(
                      'Merges all selected sheets into 1 dataset (${_totalSelectedRows} total outlets)',
                      style: TextStyle(fontSize: 11, color: theme.colorScheme.onSurface.withOpacity(0.6)),
                    ),
                  ),
                  Divider(
                    height: 1,
                    color: isDark ? const Color(0xFF334155).withOpacity(0.5) : theme.dividerColor.withOpacity(0.05),
                  ),
                  RadioListTile<bool>(
                    value: false,
                    groupValue: _combineIntoSingleBatch,
                    onChanged: (val) {
                      if (val != null) setState(() => _combineIntoSingleBatch = val);
                    },
                    dense: true,
                    activeColor: theme.colorScheme.primary,
                    title: const Text(
                      'Import as separate batches',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    subtitle: Text(
                      'Creates an individual batch for each selected sheet ($_selectedCount batches)',
                      style: TextStyle(fontSize: 11, color: theme.colorScheme.onSurface.withOpacity(0.6)),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // Action Buttons
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(null),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  onPressed: _selectedCount == 0
                      ? null
                      : () {
                          final selected = _selectedSheets.entries
                              .where((e) => e.value)
                              .map((e) => e.key)
                              .toList();
                          Navigator.of(context).pop(MultiSheetSelectionResult(
                            selectedSheets: selected,
                            combineIntoSingleBatch: _combineIntoSingleBatch,
                          ));
                        },
                  icon: const Icon(Icons.file_upload_outlined, size: 18),
                  label: Text('Import $_selectedCount Sheet${_selectedCount == 1 ? '' : 's'}'),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
