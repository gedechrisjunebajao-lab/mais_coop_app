import 'package:flutter/material.dart';

class BookkeeperMetricsGrid extends StatelessWidget {
  final int pendingReviewCount;
  final int approvedCount;
  final int inProgressCount;
  final int completedCount;

  const BookkeeperMetricsGrid({
    super.key,
    required this.pendingReviewCount,
    required this.approvedCount,
    required this.inProgressCount,
    required this.completedCount,
  });

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 1.5,
      children: [
        _buildMetricCard(
          context,
          tagText: 'Urgent',
          tagColor: const Color(0xFFFFD54F),
          textColor: Colors.black87,
          count: pendingReviewCount,
          title: 'Pending Review',
          icon: Icons.access_time,
          iconColor: const Color(0xFFFFB300),
        ),
        _buildMetricCard(
          context,
          tagText: 'Initial review passed',
          tagColor: const Color(0xFFA5D6A7),
          textColor: const Color(0xFF2E7D32),
          count: approvedCount,
          title: 'Approved',
          icon: Icons.check_circle_outline,
          iconColor: const Color(0xFF2E7D32),
        ),
        _buildMetricCard(
          context,
          tagText: 'Under investigation',
          tagColor: const Color(0xFF80DEEA),
          textColor: const Color(0xFF00838F),
          count: inProgressCount,
          title: 'In Progress',
          icon: Icons.manage_search,
          iconColor: const Color(0xFF00838F),
        ),
        _buildMetricCard(
          context,
          tagText: 'Archived Records',
          tagColor: const Color(0xFFE0E0E0),
          textColor: Colors.black54,
          count: completedCount,
          title: 'Completed',
          icon: Icons.history,
          iconColor: Colors.black54,
        ),
      ],
    );
  }

  Widget _buildMetricCard(
    BuildContext context, {
    required String tagText,
    required Color tagColor,
    required Color textColor,
    required int count,
    required String title,
    required IconData icon,
    required Color iconColor,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18.0),
        border: Border.all(
          color: const Color(0xFF2CB580).withValues(alpha: 0.4),
          width: 1.5,
        ),
      ),
      padding: const EdgeInsets.all(12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: tagColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  tagText,
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                  ),
                ),
              ),
              Text(
                '$count',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
            ],
          ),
          Row(
            children: [
              Icon(icon, color: iconColor, size: 24),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
