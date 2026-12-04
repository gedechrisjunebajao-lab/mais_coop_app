class ModuleKpi {
  const ModuleKpi({required this.label, required this.value, this.detail});

  final String label;
  final String value;
  final String? detail;
}

class ModuleRecord {
  const ModuleRecord({
    required this.id,
    required this.title,
    required this.subtitle,
    this.amountLabel,
    this.amountValue,
    this.amountDisplay,
    this.status,
    this.dateDisplay,
    this.dateValue,
    this.fields = const {},
  });

  final String id;
  final String title;
  final String subtitle;
  final String? amountLabel;
  final double? amountValue;
  final String? amountDisplay;
  final String? status;
  final String? dateDisplay;
  final DateTime? dateValue;
  final Map<String, String> fields;

  String get searchable {
    final buffer = StringBuffer()
      ..write(title.toLowerCase())
      ..write(' ')
      ..write(subtitle.toLowerCase())
      ..write(' ')
      ..write(id.toLowerCase());
    if (status != null) buffer.write(' ${status!.toLowerCase()}');
    for (final value in fields.values) {
      buffer.write(' ${value.toLowerCase()}');
    }
    return buffer.toString();
  }
}

class ModuleSnapshot {
  const ModuleSnapshot({
    required this.kpis,
    required this.records,
    this.retrievedAt,
    this.dataNote,
    this.unavailableReason,
  });

  factory ModuleSnapshot.unavailable(String reason) {
    return ModuleSnapshot(
      kpis: const [],
      records: const [],
      retrievedAt: null,
      unavailableReason: reason,
    );
  }

  final List<ModuleKpi> kpis;
  final List<ModuleRecord> records;

  /// Device time at which a successful response was received.
  ///
  /// This is never a server update time. Endpoints that expose a documented
  /// server timestamp must surface that separately; otherwise the UI may only
  /// say "Retrieved", never "Updated".
  final DateTime? retrievedAt;
  final String? dataNote;
  final String? unavailableReason;

  bool get isAvailable => unavailableReason == null;
}

class ModuleDataException implements Exception {
  const ModuleDataException(this.message);

  final String message;

  @override
  String toString() => message;
}
