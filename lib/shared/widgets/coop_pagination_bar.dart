import 'package:flutter/material.dart';

class CoopPaginationBar extends StatelessWidget {
  final int page;
  final int totalPages;
  final int recordCount;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  const CoopPaginationBar({
    super.key,
    required this.page,
    required this.totalPages,
    required this.recordCount,
    this.onPrevious,
    this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            '$recordCount records • Page $page of ${totalPages < 1 ? 1 : totalPages}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        IconButton(
          tooltip: 'Previous page',
          onPressed: onPrevious,
          icon: const Icon(Icons.chevron_left),
        ),
        IconButton(
          tooltip: 'Next page',
          onPressed: onNext,
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }
}
