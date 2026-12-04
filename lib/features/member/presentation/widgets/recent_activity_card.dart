import 'package:flutter/material.dart';

import '../../domain/entities/member_entity.dart';

class RecentActivityCard extends StatelessWidget {
  final List<PassbookActivityEntity> activities;
  final String title;
  final String subtitle;

  const RecentActivityCard({
    super.key,
    required this.activities,
    this.title = 'Passbook Activity',
    this.subtitle = 'Recent transactions recorded for your account.',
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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'RECENT PASSBOOK ACTIVITY',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey,
                  letterSpacing: 0.5,
                ),
              ),
              GestureDetector(
                onTap: () {},
                child: const Text(
                  'View all',
                  style: TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            title,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: const TextStyle(fontSize: 12, color: Colors.black54),
          ),
          const SizedBox(height: 16),
          if (activities.isEmpty)
            const Text(
              'No recent account transactions.',
              style: TextStyle(fontSize: 13, color: Colors.black54),
            )
          else
            ...activities.map((activity) => _buildActivityTile(activity)),
        ],
      ),
    );
  }

  Widget _buildActivityTile(PassbookActivityEntity activity) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                activity.title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
              Text(
                activity.date,
                style: const TextStyle(fontSize: 11, color: Colors.grey),
              ),
            ],
          ),
          Text(
            activity.amount == 0
                ? activity.status
                : '${activity.isDeduction ? "-" : "+"}₱${activity.amount.toStringAsFixed(0)}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: activity.amount == 0
                  ? Colors.black87
                  : (activity.isDeduction ? Colors.redAccent : Colors.green),
            ),
          ),
        ],
      ),
    );
  }
}
