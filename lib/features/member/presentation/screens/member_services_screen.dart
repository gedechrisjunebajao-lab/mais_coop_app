import 'package:flutter/material.dart';

import 'check_eligibility_screen.dart';
import 'loan_application_step1_screen.dart';
import 'loan_consultation_screen.dart';

class MemberServicesScreen extends StatefulWidget {
  final ValueChanged<int>? onTabSelected;

  const MemberServicesScreen({super.key, this.onTabSelected});

  @override
  State<MemberServicesScreen> createState() => _MemberServicesScreenState();
}

class _MemberServicesScreenState extends State<MemberServicesScreen> {
  Future<void> _navigateTo(Widget screen) async {
    final targetTab = await Navigator.push<int>(
      context,
      MaterialPageRoute(builder: (_) => screen),
    );
    if (targetTab != null && widget.onTabSelected != null) {
      widget.onTabSelected!(targetTab);
    }
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: () async {},
    child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Financial services',
          style: TextStyle(
            fontFamily: 'Outfit',
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: Color(0xFF172014),
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Available products and requirements from the cooperative.',
          style: TextStyle(
            fontFamily: 'Open Sans',
            fontSize: 13,
            color: Color(0xFF4C5549),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () => _navigateTo(const LoanApplicationStep1Screen()),
          icon: const Icon(Icons.add_circle_outline),
          label: const Text('Apply for Loan'),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            backgroundColor: const Color(0xFF2A7C13),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: const Icon(Icons.verified_user_outlined),
            title: const Text('Check eligibility'),
            subtitle: const Text('Review member-specific assessment details'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _navigateTo(const CheckEligibilityScreen()),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.event_outlined),
            title: const Text('Loan consultation'),
            subtitle: const Text('Request an appointment with a Loan Officer'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _navigateTo(const LoanConsultationScreen()),
          ),
        ),
      ],
    ),
  );
}
