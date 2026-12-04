import 'package:flutter/material.dart';

import '../../domain/entities/bookkeeping_dashboard_entity.dart';

class BookkeepingWorkflowChecklistCard extends StatelessWidget {
  final List<BookkeepingChecklistItemEntity> checklistItems;

  const BookkeepingWorkflowChecklistCard({
    super.key,
    required this.checklistItems,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFFF9FBFB),
        borderRadius: BorderRadius.circular(20.0),
        border: Border.all(
          color: const Color(0xFF2CB580).withValues(alpha: 0.4),
          width: 1.5,
        ),
      ),
      padding: const EdgeInsets.all(20.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Your Work',
            style: TextStyle(fontSize: 12, color: Colors.black54),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Review Workflow Checklist',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
              const Text(
                'Status',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Colors.black54,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ...checklistItems.map((item) => _buildChecklistRow(item)),
        ],
      ),
    );
  }

  Widget _buildChecklistRow(BookkeepingChecklistItemEntity item) {
    final isDone = item.status.toLowerCase() == 'done';
    final isInProgress = item.status.toLowerCase() == 'in progress';

    return Padding(
      padding: const EdgeInsets.only(bottom: 14.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(
                isDone ? Icons.check_box : Icons.check_box_outline_blank,
                color: isDone
                    ? const Color(0xFF2CB580)
                    : (isInProgress ? const Color(0xFF2CB580) : Colors.black45),
                size: 24,
              ),
              const SizedBox(width: 12),
              Text(
                item.title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.black87,
                ),
              ),
            ],
          ),
          Text(
            item.status,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: isDone
                  ? Colors.black54
                  : (isInProgress ? const Color(0xFF2CB580) : Colors.black45),
            ),
          ),
        ],
      ),
    );
  }
}
