import 'package:flutter/material.dart';
import '../screens/check_eligibility_screen.dart';
import '../screens/loan_application_step1_screen.dart';

class MemberQuickActions extends StatelessWidget {
  final VoidCallback? onApplyLoan;
  final VoidCallback? onRepayment;
  final VoidCallback? onApplication;
  final VoidCallback? onEligibility;

  const MemberQuickActions({
    super.key,
    this.onApplyLoan,
    this.onRepayment,
    this.onApplication,
    this.onEligibility,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: [
        _buildActionButton(
          context,
          icon: Icons.description_outlined,
          label: 'Apply Loan',
          color: const Color(0xFF2CB580),
          onTap: () {
            if (onApplyLoan != null) {
              onApplyLoan!();
            } else {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const LoanApplicationStep1Screen()),
              );
            }
          },
        ),
        _buildActionButton(
          context,
          icon: Icons.attach_money,
          label: 'Repayment',
          color: const Color(0xFF2CB580),
          onTap: () {
            if (onRepayment != null) {
              onRepayment!();
            }
          },
        ),
        _buildActionButton(
          context,
          icon: Icons.article_outlined,
          label: 'Application',
          color: const Color(0xFF4A90E2),
          onTap: () {
            if (onApplication != null) {
              onApplication!();
            }
          },
        ),
        _buildActionButton(
          context,
          icon: Icons.fact_check_outlined,
          label: 'Eligibility',
          color: const Color(0xFF2CB580),
          onTap: () {
            if (onEligibility != null) {
              onEligibility!();
            } else {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const CheckEligibilityScreen()),
              );
            }
          },
        ),
      ],
    );
  }

  Widget _buildActionButton(
    BuildContext context, {
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: const Color(0xFFE2ECE9),
              borderRadius: BorderRadius.circular(18.0),
            ),
            child: Center(
              child: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(12.0),
                ),
                child: Icon(icon, color: Colors.white, size: 24),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
          ),
        ],
      ),
    );
  }
}
