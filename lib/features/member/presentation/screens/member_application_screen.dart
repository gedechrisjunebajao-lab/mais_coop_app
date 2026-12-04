import 'package:flutter/material.dart';

import '../../../../app/dependency_injection.dart';
import '../../../../app/router.dart' show performSafeLogout;
import '../../../../core/network/api_exception.dart';
import '../../domain/entities/member_workspace_entities.dart';
import '../../domain/repositories/member_repository.dart';

class MemberApplicationScreen extends StatefulWidget {
  const MemberApplicationScreen({super.key});

  @override
  State<MemberApplicationScreen> createState() =>
      _MemberApplicationScreenState();
}

class _MemberApplicationScreenState extends State<MemberApplicationScreen> {
  int _selectedSegment = 0;
  bool _loading = true;
  String? _error;
  List<MemberLoanApplication> _applications = const [];

  @override
  void initState() {
    super.initState();
    _loadApplications();
  }

  Future<void> _loadApplications() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final applications = await sl<MemberRepository>().getApplications();
      if (!mounted) return;
      setState(() {
        _applications = applications;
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

  bool _isHistory(MemberLoanApplication application) =>
      const {'Paid', 'Declined', 'Cancelled'}.contains(application.status);

  List<MemberLoanApplication> get _displayedApplications => _applications
      .where((application) => _isHistory(application) == (_selectedSegment == 1))
      .toList();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: _loadApplications,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Your applications',
              style: TextStyle(
                fontFamily: 'Outfit',
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: Color(0xFF172014),
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Application status is shown as recorded by the cooperative.',
              style: TextStyle(
                fontFamily: 'Open Sans',
                fontSize: 13,
                color: Color(0xFF4C5549),
              ),
            ),
            const SizedBox(height: 16),
            _buildSegments(),
            const SizedBox(height: 16),
            if (_loading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_error != null)
              _buildError()
            else if (_displayedApplications.isEmpty)
              _buildEmpty()
            else
              ..._displayedApplications.map(_buildApplicationCard),
          ],
        ),
      ),
    );
  }

  Widget _buildSegments() => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: const Color(0xFFEEF1EC),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        _buildSegmentButton(0, 'In progress'),
        _buildSegmentButton(1, 'History'),
      ],
    ),
  );

  Widget _buildSegmentButton(int index, String label) {
    final selected = _selectedSegment == index;
    final count = _applications
        .where((item) => _isHistory(item) == (index == 1))
        .length;
    return Expanded(
      child: TextButton(
        onPressed: () => setState(() => _selectedSegment = index),
        style: TextButton.styleFrom(
          backgroundColor: selected ? Colors.white : Colors.transparent,
          foregroundColor: const Color(0xFF172014),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        ),
        child: Text('$label ($count)'),
      ),
    );
  }

  Widget _buildApplicationCard(MemberLoanApplication application) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        title: Text(application.productName),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            '${application.id}\n'
            'Amount requested: ₱${application.requestedAmount.toStringAsFixed(2)}\n'
            'Status: ${application.status}',
          ),
        ),
        isThreeLine: true,
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _showApplicationDetails(application),
      ),
    );
  }

  void _showApplicationDetails(MemberLoanApplication application) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            Text(
              application.productName,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            _detailRow('Reference', application.id),
            _detailRow(
              'Requested amount',
              '₱${application.requestedAmount.toStringAsFixed(2)}',
            ),
            _detailRow('Term', '${application.loanTerm} months'),
            _detailRow('Status', application.status),
            _detailRow(
              'Submitted',
              application.applicationDate == null
                  ? 'Unavailable'
                  : _formatDate(application.applicationDate!),
            ),
            _detailRow('Purpose', application.loanPurpose),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 120, child: Text(label)),
        Expanded(child: Text(value)),
      ],
    ),
  );

  Widget _buildError() => _messageCard(
    icon: Icons.error_outline,
    text: 'Applications could not be loaded.\n$_error',
    action: TextButton(onPressed: _loadApplications, child: const Text('Retry')),
  );

  Widget _buildEmpty() => _messageCard(
    icon: Icons.inbox_outlined,
    text: _selectedSegment == 0
        ? 'No in-progress applications.'
        : 'No application history.',
  );

  Widget _messageCard({
    required IconData icon,
    required String text,
    Widget? action,
  }) => Card(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Icon(icon, size: 32, color: const Color(0xFF70796D)),
          const SizedBox(height: 8),
          Text(text, textAlign: TextAlign.center),
          ?action,
        ],
      ),
    ),
  );

  String _formatDate(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}
