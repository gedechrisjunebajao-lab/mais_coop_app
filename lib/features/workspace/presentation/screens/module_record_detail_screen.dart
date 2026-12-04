import 'package:flutter/material.dart';

import '../../../../app/presentation/theme.dart';
import '../../../../core/formatting/display_format.dart';
import '../../../../core/navigation/module_definition.dart';
import '../../../../core/presentation/widgets/module_ui.dart';
import '../../../../core/presentation/widgets/record_list_tile.dart';
import '../../data/module_models.dart';

class ModuleRecordDetailScreen extends StatelessWidget {
  const ModuleRecordDetailScreen({
    super.key,
    required this.module,
    required this.record,
  });

  final ModuleDefinition module;
  final ModuleRecord record;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgCanvas,
      appBar: MaisAppBar(
        title: record.title,
        subtitle: '${module.code} ${module.acronym} · Record detail',
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          _RecordSummary(record: record),
          const SizedBox(height: 12),
          RecordDetailSection(title: 'Record details', fields: record.fields),
          const SizedBox(height: 4),
          const _AuditNote(),
        ],
      ),
    );
  }
}

class _RecordSummary extends StatelessWidget {
  const _RecordSummary({required this.record});

  final ModuleRecord record;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.brandPrimaryTint,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.brandPrimaryBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  record.title,
                  style: const TextStyle(
                    fontFamily: AppTheme.fontHeading,
                    fontSize: 18,
                    height: 1.3,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
              if (record.status != null) ...[
                const SizedBox(width: 8),
                Flexible(child: StatusChip(status: record.status!)),
              ],
            ],
          ),
          if (record.subtitle.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              record.subtitle,
              style: const TextStyle(
                fontFamily: AppTheme.fontBody,
                fontSize: 12,
                height: 1.5,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
          if (record.amountDisplay != null) ...[
            const SizedBox(height: 14),
            Text(
              record.amountLabel ?? 'Amount',
              style: const TextStyle(
                fontFamily: AppTheme.fontBody,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppTheme.textSecondary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              record.amountDisplay!,
              style: const TextStyle(
                fontFamily: AppTheme.fontHeading,
                fontSize: 24,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              _Meta(
                icon: Icons.tag,
                value: record.id.isEmpty ? 'Not set' : record.id,
              ),
              if (record.dateValue != null)
                _Meta(
                  icon: Icons.event_outlined,
                  value: formatDate(record.dateValue),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.value});

  final IconData icon;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppTheme.brandSecondary),
        const SizedBox(width: 5),
        Text(
          value,
          style: const TextStyle(
            fontFamily: AppTheme.fontBody,
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: AppTheme.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _AuditNote extends StatelessWidget {
  const _AuditNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfacePrimary,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.borderSubtle),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.history, size: 20, color: AppTheme.brandSecondary),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Audit and activity',
                  style: TextStyle(
                    fontFamily: AppTheme.fontHeading,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Every sensitive action on this record is recorded by the '
                  'backend. The mobile audit timeline will appear here when '
                  'the authorized audit endpoint is enabled.',
                  style: TextStyle(
                    fontFamily: AppTheme.fontBody,
                    fontSize: 12,
                    height: 1.5,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
