const List<String> _monthNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Formats an amount for display only. Financial arithmetic stays on the
/// backend; the client never recalculates balances.
String formatMoney(num? value) {
  if (value == null) return 'Not set';
  final negative = value < 0;
  final fixed = value.abs().toStringAsFixed(2);
  final parts = fixed.split('.');
  final digits = parts.first;
  final buffer = StringBuffer();
  for (var index = 0; index < digits.length; index++) {
    if (index > 0 && (digits.length - index) % 3 == 0) {
      buffer.write(',');
    }
    buffer.write(digits[index]);
  }
  return '${negative ? '-' : ''}PHP $buffer.${parts.last}';
}

String formatCount(num? value) {
  if (value == null) return 'Not set';
  return value.round().toString();
}

String formatDate(DateTime? value) {
  if (value == null) return 'Not set';
  final local = value.toLocal();
  return '${_monthNames[local.month - 1]} ${local.day}, ${local.year}';
}

String formatDateTime(DateTime? value) {
  if (value == null) return 'Not set';
  final local = value.toLocal();
  final hour = local.hour == 0
      ? 12
      : local.hour > 12
      ? local.hour - 12
      : local.hour;
  final minute = local.minute.toString().padLeft(2, '0');
  final suffix = local.hour >= 12 ? 'PM' : 'AM';
  return '${formatDate(local)} $hour:$minute $suffix';
}
