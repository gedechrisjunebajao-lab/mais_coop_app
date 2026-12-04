import 'package:flutter/material.dart';

import '../../../../app/dependency_injection.dart';
import '../../../../app/router.dart' show performSafeLogout;
import '../../../../core/network/api_exception.dart';
import '../../domain/entities/member_workspace_entities.dart';
import '../../domain/repositories/member_repository.dart';

class CheckEligibilityScreen extends StatefulWidget {
  const CheckEligibilityScreen({super.key});

  @override
  State<CheckEligibilityScreen> createState() => _CheckEligibilityScreenState();
}

class _CheckEligibilityScreenState extends State<CheckEligibilityScreen> {
  bool _loading = true;
  String? _error;
  MemberEligibilityAssessment? _assessment;

  @override
  void initState() {
    super.initState();
    _loadAssessment();
  }

  Future<void> _loadAssessment() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final assessment = await sl<MemberRepository>().getEligibility();
      if (!mounted) return;
      setState(() {
        _assessment = assessment;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
      if (error is ApiException && error.statusCode == 401) {
        await performSafeLogout(context);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF5F7F4),
    appBar: AppBar(
      title: const Text('Eligibility assessment'),
      backgroundColor: Colors.white,
      foregroundColor: const Color(0xFF172014),
    ),
    body: RefreshIndicator(
      onRefresh: _loadAssessment,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            _message('Eligibility data could not be loaded.\n$_error', true)
          else if (_assessment != null)
            _buildAssessment(_assessment!),
        ],
      ),
    ),
  );

  Widget _buildAssessment(MemberEligibilityAssessment assessment) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Assessment: ${assessment.status}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(assessment.message),
              const Divider(height: 28),
              _row('Member ID', assessment.memberId),
              _row('Membership status', assessment.membershipStatus),
              _row('Account status', assessment.accountStatus),
              _row(
                'Share capital',
                '₱${assessment.shareCapital.toStringAsFixed(2)}',
              ),
              if (assessment.savingsBalance > 0)
                _row(
                  'Savings balance (₱2,000 min)',
                  '₱${assessment.savingsBalance.toStringAsFixed(2)}',
                ),
              _row(
                'Outstanding loan balance',
                '₱${assessment.outstandingLoanBalance.toStringAsFixed(2)}',
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      for (final product in assessment.productRequirements)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.productName,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (product.requirements.isEmpty)
                  const Text('No product requirements are configured.')
                else
                  ...product.requirements.map(
                    (requirement) => Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text('• $requirement'),
                    ),
                  ),
              ],
            ),
          ),
        ),
    ],
  );

  Widget _row(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(label, style: const TextStyle(color: Color(0xFF70796D))),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(value, textAlign: TextAlign.end),
        ),
      ],
    ),
  );

  Widget _message(String text, bool showRetry) => Card(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Text(text, textAlign: TextAlign.center),
          if (showRetry)
            TextButton(onPressed: _loadAssessment, child: const Text('Retry')),
        ],
      ),
    ),
  );
}
