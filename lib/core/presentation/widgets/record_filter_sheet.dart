import 'package:flutter/material.dart';

import '../../../app/presentation/theme.dart';

enum RecordSort {
  newest('Newest first'),
  oldest('Oldest first'),
  amountHigh('Amount: high to low'),
  amountLow('Amount: low to high'),
  name('Name: A to Z');

  const RecordSort(this.label);

  final String label;
}

class RecordFilterSelection {
  const RecordFilterSelection({this.status, this.sort = RecordSort.newest});

  final String? status;
  final RecordSort sort;

  int get activeCount =>
      (status == null ? 0 : 1) + (sort == RecordSort.newest ? 0 : 1);
}

Future<RecordFilterSelection?> showRecordFilterSheet(
  BuildContext context, {
  required List<String> statuses,
  required RecordFilterSelection current,
}) {
  return showModalBottomSheet<RecordFilterSelection>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) {
      return _RecordFilterSheet(statuses: statuses, initial: current);
    },
  );
}

class _RecordFilterSheet extends StatefulWidget {
  const _RecordFilterSheet({required this.statuses, required this.initial});

  final List<String> statuses;
  final RecordFilterSelection initial;

  @override
  State<_RecordFilterSheet> createState() => _RecordFilterSheetState();
}

class _RecordFilterSheetState extends State<_RecordFilterSheet> {
  String? _status;
  RecordSort _sort = RecordSort.newest;

  @override
  void initState() {
    super.initState();
    _status = widget.initial.status;
    _sort = widget.initial.sort;
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          4,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Filter and sort',
                      style: TextStyle(
                        fontFamily: AppTheme.fontHeading,
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close filters',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Status',
                style: TextStyle(
                  fontFamily: AppTheme.fontBody,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _StatusChoice(
                    label: 'All statuses',
                    selected: _status == null,
                    onSelected: () => setState(() => _status = null),
                  ),
                  for (final status in widget.statuses)
                    _StatusChoice(
                      label: status,
                      selected: _status == status,
                      onSelected: () => setState(() => _status = status),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              const Text(
                'Sort by',
                style: TextStyle(
                  fontFamily: AppTheme.fontBody,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              for (final sort in RecordSort.values)
                _SortRow(
                  sort: sort,
                  selected: _sort == sort,
                  onTap: () => setState(() => _sort = sort),
                ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        setState(() {
                          _status = null;
                          _sort = RecordSort.newest;
                        });
                      },
                      child: const Text('Reset'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: () {
                        Navigator.pop(
                          context,
                          RecordFilterSelection(status: _status, sort: _sort),
                        );
                      },
                      child: const Text('Apply'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusChoice extends StatelessWidget {
  const _StatusChoice({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
      labelStyle: TextStyle(
        fontFamily: AppTheme.fontBody,
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: selected ? AppTheme.textPrimary : AppTheme.textSecondary,
      ),
      selectedColor: AppTheme.brandPrimaryTint,
      backgroundColor: AppTheme.surfaceSecondary,
      side: BorderSide(
        color: selected ? AppTheme.brandSecondary : AppTheme.borderSubtle,
      ),
      showCheckmark: false,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    );
  }
}

class _SortRow extends StatelessWidget {
  const _SortRow({
    required this.sort,
    required this.selected,
    required this.onTap,
  });

  final RecordSort sort;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              size: 20,
              color: selected ? AppTheme.brandSecondary : AppTheme.textTertiary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                sort.label,
                style: TextStyle(
                  fontFamily: AppTheme.fontBody,
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: AppTheme.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
