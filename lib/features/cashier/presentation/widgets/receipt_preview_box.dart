import 'package:flutter/material.dart';

class ReceiptPreviewBox extends StatelessWidget {
  const ReceiptPreviewBox({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16.0),
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).colorScheme.outline),
        borderRadius: BorderRadius.circular(8.0),
      ),
      child: const Center(child: Text('Receipt Preview Box')),
    );
  }
}
