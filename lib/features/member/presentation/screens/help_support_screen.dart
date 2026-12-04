import 'package:flutter/material.dart';

class HelpSupportScreen extends StatefulWidget {
  final VoidCallback? onBack;

  const HelpSupportScreen({super.key, this.onBack});

  @override
  State<HelpSupportScreen> createState() => _HelpSupportScreenState();
}

class _HelpSupportScreenState extends State<HelpSupportScreen> {
  String _searchQuery = '';
  final _ticketController = TextEditingController();
  bool _submittingTicket = false;

  @override
  void dispose() {
    _ticketController.dispose();
    super.dispose();
  }

  final List<_FaqItem> _faqs = [
    _FaqItem(
      'How do I apply for a cooperative loan?',
      'Go to the Services tab, choose from the available loan products, and follow the step-by-step application wizard.',
    ),
    _FaqItem(
      'What is the 30% Net Take-Home Pay rule?',
      'Cooperative policy requires that your monthly deductions and loan amortizations do not exceed 70% of your net salary.',
    ),
    _FaqItem(
      'How do I make advance repayments (Pay Early)?',
      'Navigate to the Repayment tab, tap the "Pay Early / Advance" button, select your e-wallet or bank, and complete the verification.',
    ),
    _FaqItem(
      'How can I check my share capital and savings balance?',
      'Your total co-op equity and savings balance are displayed directly on your digital membership card on the Home dashboard.',
    ),
  ];

  List<_FaqItem> get _filteredFaqs {
    return _faqs
        .where(
          (faq) =>
              faq.question.toLowerCase().contains(_searchQuery.toLowerCase()) ||
              faq.answer.toLowerCase().contains(_searchQuery.toLowerCase()),
        )
        .toList();
  }

  void _submitSupportTicket() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text(
            'Submit Support Ticket',
            style: TextStyle(fontFamily: 'Outfit', fontWeight: FontWeight.bold),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _ticketController,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: 'Describe your issue or inquiry...',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: _submittingTicket
                  ? null
                  : () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: _submittingTicket
                  ? null
                  : () async {
                      if (_ticketController.text.trim().isEmpty) {
                        ScaffoldMessenger.of(dialogContext).showSnackBar(
                          const SnackBar(
                            content: Text('Please describe your issue.'),
                          ),
                        );
                        return;
                      }
                      setDialogState(() => _submittingTicket = true);
                      await Future<void>.delayed(
                        const Duration(milliseconds: 350),
                      );
                      if (!dialogContext.mounted) return;
                      setDialogState(() => _submittingTicket = false);
                      Navigator.pop(dialogContext);
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Support ticket submitted.'),
                        ),
                      );
                      _ticketController.clear();
                    },
              child: _submittingTicket
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Submit'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (widget.onBack != null) ...[
          GestureDetector(
            onTap: widget.onBack,
            child: Row(
              children: const [
                Icon(Icons.arrow_back, size: 18, color: Color(0xFF172014)),
                SizedBox(width: 6),
                Text(
                  'Back to More',
                  style: TextStyle(
                    fontFamily: 'Open Sans',
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF172014),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        const Text(
          'Help & Support',
          style: TextStyle(
            fontFamily: 'Outfit',
            fontWeight: FontWeight.bold,
            fontSize: 20,
            color: Color(0xFF172014),
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          onChanged: (val) => setState(() => _searchQuery = val),
          decoration: InputDecoration(
            hintText: 'Search FAQ or troubleshooting...',
            prefixIcon: const Icon(Icons.search, color: Color(0xFF70796D)),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        const SizedBox(height: 20),
        const Text(
          'Contact Support',
          style: TextStyle(
            fontFamily: 'Outfit',
            fontWeight: FontWeight.bold,
            fontSize: 16,
            color: Color(0xFF172014),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _buildContactCard(
                Icons.support_agent,
                'Submit Ticket',
                _submitSupportTicket,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildContactCard(
                Icons.phone_outlined,
                'Phone Support',
                () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Cooperative support: (02) 8123-4567'),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildContactCard(Icons.email_outlined, 'Email Us', () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Email sent to support@maiscoop.org'),
                  ),
                );
              }),
            ),
          ],
        ),
        const SizedBox(height: 24),
        const Text(
          'Frequently Asked Questions',
          style: TextStyle(
            fontFamily: 'Outfit',
            fontWeight: FontWeight.bold,
            fontSize: 16,
            color: Color(0xFF172014),
          ),
        ),
        const SizedBox(height: 10),
        ..._filteredFaqs.map(
          (faq) => Container(
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFD7DED3)),
            ),
            child: Material(
              color: Colors.transparent,
              child: ExpansionTile(
                title: Text(
                  faq.question,
                  style: const TextStyle(
                    fontFamily: 'Open Sans',
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF172014),
                  ),
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Text(
                      faq.answer,
                      style: const TextStyle(
                        fontFamily: 'Open Sans',
                        fontSize: 12,
                        color: Color(0xFF4C5549),
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildContactCard(IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFD7DED3)),
        ),
        child: Column(
          children: [
            Icon(icon, color: const Color(0xFF2A7C13), size: 24),
            const SizedBox(height: 8),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Open Sans',
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: Color(0xFF172014),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FaqItem {
  final String question;
  final String answer;
  _FaqItem(this.question, this.answer);
}
