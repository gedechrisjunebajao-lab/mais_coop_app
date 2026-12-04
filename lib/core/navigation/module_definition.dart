import 'package:flutter/material.dart';

/// Domains group the fifteen cooperative modules in the mobile catalogue.
enum ModuleDomain {
  membership('Membership & Accounts'),
  treasury('Cash & Treasury'),
  loans('Loan Management'),
  accounting('Accounting'),
  analytics('Executive Analytics'),
  consolidation('Consolidation');

  const ModuleDomain(this.label);

  final String label;
}

/// Actions a role can hold inside a module. The backend remains authoritative.
enum ModuleAction {
  view('View'),
  create('Create'),
  edit('Edit'),
  verify('Verify'),
  approve('Approve'),
  post('Post'),
  release('Release'),
  export('Export'),
  reconcile('Reconcile'),
  generate('Generate'),
  administer('Administer');

  const ModuleAction(this.label);

  final String label;
}

/// The authoritative API family that feeds a module landing screen.
enum ModuleDataSource { unavailable, capital, transactions, loans, dashboard }

class ModuleDefinition {
  const ModuleDefinition({
    required this.code,
    required this.acronym,
    required this.name,
    required this.description,
    required this.purpose,
    required this.domain,
    required this.icon,
    required this.routeSegment,
    required this.source,
    required this.capabilities,
    this.unavailableReason,
    this.dataNote,
  });

  /// Two-digit catalogue code from the legacy module inventory, such as 03.
  final String code;

  /// Legacy acronym, such as VTX.
  final String acronym;

  final String name;
  final String description;
  final String purpose;
  final ModuleDomain domain;
  final IconData icon;
  final String routeSegment;
  final ModuleDataSource source;

  /// Capabilities rendered in the module workspace so the screen is useful
  /// even while its dedicated backend service is pending.
  final List<String> capabilities;

  final String? unavailableReason;
  final String? dataNote;

  String get title => '$code $acronym';
}
