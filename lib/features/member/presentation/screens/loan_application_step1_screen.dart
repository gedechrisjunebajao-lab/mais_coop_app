import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/dependency_injection.dart';
import '../../../../app/router.dart' show performSafeLogout;
import '../../../../core/network/api_exception.dart';
import '../../../../core/policy/clasecco_policy.dart';
import '../../domain/entities/member_entity.dart';
import '../../domain/entities/member_workspace_entities.dart';
import '../../domain/repositories/member_repository.dart';

class LoanApplicationStep1Screen extends StatefulWidget {
  final MemberLoanProduct? product;

  const LoanApplicationStep1Screen({super.key, this.product});

  @override
  State<LoanApplicationStep1Screen> createState() =>
      _LoanApplicationStep1ScreenState();
}

class _LoanApplicationStep1ScreenState
    extends State<LoanApplicationStep1Screen> {
  final _amountController = TextEditingController();
  final _loanPurposeController = TextEditingController();
  final _officeNameController =
      TextEditingController(text: 'LGU Claveria Municipal Hall');
  final _spouseNameController = TextEditingController();
  final _cellphoneController = TextEditingController();
  final _addressController =
      TextEditingController(text: 'Poblacion, Claveria, Misamis Oriental');
  final _monthlyIncomeController = TextEditingController(text: '25000');
  final _sourceOfIncomeController =
      TextEditingController(text: 'Member Employment');
  final _monthlyExpensesController = TextEditingController(text: '10000');
  final _totalShareCapitalController = TextEditingController();
  final _totalSavingsController = TextEditingController();
  final _netTakeHomePayController = TextEditingController(text: '15000');
  final _previousLoanBalController = TextEditingController(text: '0');
  final _coMakerNameController = TextEditingController();
  final _coMaker2NameController = TextEditingController();
  final _coMakerAmountController = TextEditingController();

  final Map<String, TextEditingController> _requirementControllers = {};
  List<MemberLoanProduct> _products = const [];
  MemberEntity? _member;
  MemberLoanProduct? _selectedProduct;
  int _selectedTermMonths = 12;
  int _step = 0;
  bool _loading = true;
  bool _submitting = false;
  bool _promissoryAccepted = true;
  String? _error;
  MemberLoanApplication? _submittedApplication;

  @override
  void initState() {
    super.initState();
    _loadProductsAndAccount();
  }

  @override
  void dispose() {
    _amountController.dispose();
    _loanPurposeController.dispose();
    _officeNameController.dispose();
    _spouseNameController.dispose();
    _cellphoneController.dispose();
    _addressController.dispose();
    _monthlyIncomeController.dispose();
    _sourceOfIncomeController.dispose();
    _monthlyExpensesController.dispose();
    _totalShareCapitalController.dispose();
    _totalSavingsController.dispose();
    _netTakeHomePayController.dispose();
    _previousLoanBalController.dispose();
    _coMakerNameController.dispose();
    _coMaker2NameController.dispose();
    _coMakerAmountController.dispose();
    for (final controller in _requirementControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  List<int> _termsForProduct(MemberLoanProduct product) {
    final rule = ClaseccoLoanCalculator.resolveRule(
      product.name,
      fallbackMonthlyRate: product.interestRate,
      maxTermMonths: product.maximumTermMonths,
    );
    final valid = rule.allowedTermsMonths
        .where((term) => term > 0 && term <= product.maximumTermMonths)
        .toList();
    if (valid.isNotEmpty) return valid;
    return [product.maximumTermMonths > 0 ? product.maximumTermMonths : 1];
  }

  List<double> _quickAmountsForProduct(MemberLoanProduct product) {
    final rule = ClaseccoLoanCalculator.resolveRule(product.name);
    return rule.quickAmounts
        .where(
          (amt) => amt >= product.minimumAmount && amt <= product.maximumAmount,
        )
        .toList();
  }

  void _syncRequirementControllers(MemberLoanProduct product) {
    for (final controller in _requirementControllers.values) {
      controller.dispose();
    }
    _requirementControllers.clear();
    for (final requirement in product.eligibilityRequirements) {
      _requirementControllers[requirement] = TextEditingController();
    }
  }

  Future<void> _loadProductsAndAccount() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = sl<MemberRepository>();
      final fetchedProducts = await repo.getLoanProducts();
      final memberEntity = await repo.getDashboard();
      if (!mounted) return;

      final uniqueProducts = <String, MemberLoanProduct>{};
      for (final item in fetchedProducts) {
        final normalizedKey = item.name
            .toLowerCase()
            .replaceAll('-', ' ')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
        uniqueProducts[normalizedKey] = item;
      }
      final products = uniqueProducts.values.toList();

      MemberLoanProduct? selected;
      final widgetProduct = widget.product;
      if (widgetProduct != null) {
        for (final item in products) {
          if (item.id == widgetProduct.id) {
            selected = item;
            break;
          }
        }
        if (selected == null) {
          selected = widgetProduct;
          products.insert(0, widgetProduct);
        }
      }
      final prod = selected ?? (products.isNotEmpty ? products.first : null);

      setState(() {
        _member = memberEntity;
        _products = products;
        _selectedProduct = prod;
        if (prod != null) {
          final terms = _termsForProduct(prod);
          _selectedTermMonths = terms.first;
          final defaultAmount = prod.minimumAmount > 0 ? prod.minimumAmount : 0;
          if (defaultAmount > 0) {
            _amountController.text = defaultAmount.toStringAsFixed(0);
            _coMakerAmountController.text = defaultAmount.toStringAsFixed(0);
          }
          _syncRequirementControllers(prod);
        }
        _totalShareCapitalController.text =
            memberEntity.shareCapital.toStringAsFixed(2);
        _totalSavingsController.text =
            memberEntity.savingsBalance.toStringAsFixed(2);
        if (memberEntity.phoneNumber.isNotEmpty) {
          _cellphoneController.text = memberEntity.phoneNumber;
        }
        if (memberEntity.position.isNotEmpty) {
          _sourceOfIncomeController.text = memberEntity.position;
        }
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

  void _selectProduct(MemberLoanProduct product) {
    final terms = _termsForProduct(product);
    setState(() {
      _selectedProduct = product;
      _selectedTermMonths = terms.first;
      if (product.minimumAmount > 0) {
        _amountController.text = product.minimumAmount.toStringAsFixed(0);
        _coMakerAmountController.text =
            product.minimumAmount.toStringAsFixed(0);
      }
      _syncRequirementControllers(product);
    });
  }

  void _recalculateNetTakeHome() {
    final income = double.tryParse(_monthlyIncomeController.text.trim()) ?? 0;
    final expenses =
        double.tryParse(_monthlyExpensesController.text.trim()) ?? 0;
    final net = (income - expenses).clamp(0, double.infinity);
    _netTakeHomePayController.text = net.toStringAsFixed(2);
  }

  int _requiredCoMakerCount(MemberLoanProduct product, double amount) {
    final rule = ClaseccoLoanCalculator.resolveRule(product.name);
    if (rule.requiredCoMakers == 0) return 0;
    final share = _member?.shareCapital ?? 0;
    final savings = _member?.savingsBalance ?? 0;
    if (rule.key == 'long_term' && (share + savings) >= amount) {
      return 0;
    }
    if (rule.key == 'travel' && amount >= 10000 && share >= 30000) {
      return 0;
    }
    return rule.requiredCoMakers;
  }

  bool _validateStep1() {
    final product = _selectedProduct;
    if (product == null) return false;
    final cents = ClaseccoSecurity.parseStrictCents(_amountController.text);
    if (cents == null || cents <= 0) {
      _showMessage('Enter a valid loan amount (up to 2 decimal places).');
      return false;
    }
    final amount = ClaseccoSecurity.fromCents(cents);
    if (amount < product.minimumAmount || amount > product.maximumAmount) {
      _showMessage(
        'Amount must be between ${ClaseccoSecurity.formatPeso(product.minimumAmount)} and ${ClaseccoSecurity.formatPeso(product.maximumAmount)}.',
      );
      return false;
    }
    if (_selectedTermMonths <= 0 ||
        _selectedTermMonths > product.maximumTermMonths) {
      _showMessage(
        'Loan term must be between 1 and ${product.maximumTermMonths} months.',
      );
      return false;
    }
    _coMakerAmountController.text = amount.toStringAsFixed(2);
    return true;
  }

  bool _validateStep2() {
    if (_loanPurposeController.text.trim().isEmpty) {
      _showMessage('Enter the loan purpose.');
      return false;
    }
    if (_officeNameController.text.trim().isEmpty ||
        _addressController.text.trim().isEmpty ||
        _monthlyIncomeController.text.trim().isEmpty) {
      _showMessage(
        'Complete required borrower details (Office, Address, Monthly Income).',
      );
      return false;
    }
    for (final entry in _requirementControllers.entries) {
      if (entry.value.text.trim().isEmpty) {
        _showMessage('Provide supporting detail for "${entry.key}".');
        return false;
      }
    }
    return true;
  }

  bool _validateStep3() {
    final product = _selectedProduct;
    final amount = double.tryParse(_amountController.text.trim()) ?? 0;
    if (product == null) return false;
    final coMakersNeeded = _requiredCoMakerCount(product, amount);
    if (coMakersNeeded >= 1 && _coMakerNameController.text.trim().isEmpty) {
      _showMessage('Enter Co-Maker 1 name for the Promissory Note.');
      return false;
    }
    if (coMakersNeeded >= 2 && _coMaker2NameController.text.trim().isEmpty) {
      _showMessage('Long Term Loan requires 2 co-makers per CLASECCO policy.');
      return false;
    }
    if (!_promissoryAccepted) {
      _showMessage('Acknowledge the Promissory Note & RA 10173 privacy notice.');
      return false;
    }
    return true;
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _submitApplication() async {
    if (!_validateStep3()) return;
    final product = _selectedProduct;
    final cents = ClaseccoSecurity.parseStrictCents(_amountController.text);
    if (product == null || cents == null) return;
    final amount = ClaseccoSecurity.fromCents(cents);
    final prevBalance =
        double.tryParse(_previousLoanBalController.text.trim()) ?? 0;

    setState(() {
      _submitting = true;
      _error = null;
    });

    final details = <String, dynamic>{
      'loanPurpose': _loanPurposeController.text.trim(),
      'officeName': _officeNameController.text.trim(),
      'spouseName': _spouseNameController.text.trim(),
      'cellphoneNo': _cellphoneController.text.trim(),
      'address': _addressController.text.trim(),
      'monthlyIncome': _monthlyIncomeController.text.trim(),
      'sourceOfIncome': _sourceOfIncomeController.text.trim(),
      'monthlyExpenses': _monthlyExpensesController.text.trim(),
      'netTakeHomePay': _netTakeHomePayController.text.trim(),
      'previousLoanBalance': prevBalance.toStringAsFixed(2),
      'coMakerName': _coMakerNameController.text.trim(),
      if (_coMaker2NameController.text.trim().isNotEmpty)
        'coMaker2Name': _coMaker2NameController.text.trim(),
      'coMakerAmount': _coMakerAmountController.text.trim(),
      'promissoryNoteAccepted': _promissoryAccepted,
    };
    final documents = <String, dynamic>{};
    for (final entry in _requirementControllers.entries) {
      documents[entry.key] = entry.value.text.trim();
    }

    try {
      final application = await sl<MemberRepository>().submitApplication(
        loanProductId: product.id,
        requestedAmount: amount,
        loanTerm: _selectedTermMonths,
        loanPurpose: _loanPurposeController.text.trim(),
        applicationDetails: details,
        supportingDocuments: documents,
      );
      if (!mounted) return;
      setState(() {
        _submittedApplication = application;
        _submitting = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _submitting = false;
      });
      if (error is ApiException && error.statusCode == 401) {
        await performSafeLogout(context);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7F4),
      appBar: AppBar(
        title: const Text('CLASECCO Loan Application'),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF172014),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _submittedApplication != null
              ? _buildSuccess(_submittedApplication!)
              : RefreshIndicator(
                  onRefresh: _loadProductsAndAccount,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    children: [
                      _buildStepIndicator(),
                      const SizedBox(height: 16),
                      if (_error != null) _buildError(),
                      if (_step == 0)
                        _buildStep1()
                      else if (_step == 1)
                        _buildStep2()
                      else
                        _buildStep3(),
                    ],
                  ),
                ),
    );
  }

  Widget _buildStepIndicator() => Row(
        children: List.generate(3, (index) {
          final active = index == _step;
          final complete = index < _step;
          return Expanded(
            child: Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: active || complete
                      ? const Color(0xFF2A7C13)
                      : const Color(0xFFCBD2C7),
                  foregroundColor: Colors.white,
                  child: Text('${index + 1}'),
                ),
                if (index < 2)
                  Expanded(
                    child: Container(
                      height: 2,
                      color: complete
                          ? const Color(0xFF2A7C13)
                          : const Color(0xFFCBD2C7),
                    ),
                  ),
              ],
            ),
          );
        }),
      );

  Widget _buildStep1() {
    final product = _selectedProduct;
    final allowedTerms = product != null ? _termsForProduct(product) : [12];
    final quickAmounts =
        product != null ? _quickAmountsForProduct(product) : const <double>[];
    final parsedAmount = double.tryParse(_amountController.text.trim()) ??
        (product?.minimumAmount ?? 0);
    final rule = product != null
        ? ClaseccoLoanCalculator.resolveRule(
            product.name,
            fallbackMonthlyRate: product.interestRate,
            maxTermMonths: product.maximumTermMonths,
          )
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Step 1: Loan Type, Amount & Policy Term',
          style: TextStyle(
            fontFamily: 'Outfit',
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        if (_products.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text('No active loan products are available.'),
            ),
          )
        else ...[
          DropdownButtonFormField<MemberLoanProduct>(
            initialValue: product,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Loan Type',
              border: OutlineInputBorder(),
            ),
            items: _products
                .map(
                  (item) => DropdownMenuItem(
                    value: item,
                    child: Text(item.name, overflow: TextOverflow.ellipsis),
                  ),
                )
                .toList(),
            onChanged: (value) {
              if (value != null) _selectProduct(value);
            },
          ),
          if (product != null && rule != null) ...[
            const SizedBox(height: 12),
            _buildProductPolicyCard(product, rule, parsedAmount),
            const SizedBox(height: 16),
            TextField(
              key: const Key('requested_amount'),
              controller: _amountController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
              ],
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Requested Loan Amount',
                prefixText: '₱ ',
                helperText:
                    'Range: ${ClaseccoSecurity.formatPeso(product.minimumAmount)} – ${ClaseccoSecurity.formatPeso(product.maximumAmount)}',
                border: const OutlineInputBorder(),
              ),
            ),
            if (quickAmounts.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: quickAmounts
                    .map(
                      (amt) => ActionChip(
                        label: Text(ClaseccoSecurity.formatPeso(amt)),
                        onPressed: () {
                          setState(() {
                            _amountController.text = amt.toStringAsFixed(0);
                          });
                        },
                      ),
                    )
                    .toList(),
              ),
            ],
            const SizedBox(height: 16),
            DropdownButtonFormField<int>(
              initialValue: allowedTerms.contains(_selectedTermMonths)
                  ? _selectedTermMonths
                  : allowedTerms.first,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Loan Term (CLASECCO Policy)',
                helperText:
                    '1 quincena = 2 payments/month. Monthly Share ₱100 + Savings ₱100 apply.',
                border: OutlineInputBorder(),
              ),
              items: allowedTerms
                  .map(
                    (term) => DropdownMenuItem(
                      value: term,
                      child: Text(
                        term >= 12 && term % 12 == 0
                            ? '$term months (${term ~/ 12} ${term == 12 ? 'Year' : 'Years'})'
                            : '$term ${term == 1 ? 'month' : 'months'} (${term * 2} quincenas)',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) setState(() => _selectedTermMonths = value);
              },
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  if (_validateStep1()) setState(() => _step = 1);
                },
                child: const Text('Continue'),
              ),
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildProductPolicyCard(
    MemberLoanProduct product,
    ClaseccoLoanRule rule,
    double amount,
  ) {
    final reqShare = rule.requiredShareFor(amount);
    final memberShare = _member?.shareCapital ?? 0;
    final memberSavings = _member?.savingsBalance ?? 0;
    final meetsShare = memberShare >= reqShare;
    final meetsSavings = memberSavings >= rule.requiredSavings;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'CLASECCO 2026 Policy Terms — ${product.name}',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: Color(0xFF007A5E),
              ),
            ),
            const SizedBox(height: 8),
            _summaryRow('Interest Rate', rule.rateLabel),
            _summaryRow(
              'Required Share',
              '${ClaseccoSecurity.formatPeso(reqShare)} ${meetsShare ? '(Met)' : '(Shortfall)'}',
            ),
            _summaryRow(
              'Required Savings',
              '${ClaseccoSecurity.formatPeso(rule.requiredSavings)} ${meetsSavings ? '(Met)' : '(Shortfall)'}',
            ),
            _summaryRow(
              'Late Penalty',
              '${(rule.latePenaltyMonthly * 100).toStringAsFixed(0)}%/month (5-day grace)',
            ),
            _summaryRow('Release Method', rule.releaseRule),
          ],
        ),
      ),
    );
  }

  Widget _buildStep2() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Step 2: Borrower Application Details',
          style: TextStyle(
            fontFamily: 'Outfit',
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('loan_purpose'),
          controller: _loanPurposeController,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Loan Purpose',
            hintText: 'e.g., Medical expenses, tuition, home repair',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _officeNameController,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Office / Agency Name',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _spouseNameController,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Spouse Name (optional)',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _cellphoneController,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
            labelText: 'Cellphone No.',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _addressController,
          maxLines: 2,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Residential Address',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _monthlyIncomeController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(_recalculateNetTakeHome),
          decoration: const InputDecoration(
            labelText: 'Monthly Salary / Income',
            prefixText: '₱ ',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _sourceOfIncomeController,
          readOnly: true,
          decoration: const InputDecoration(
            labelText: 'Source/s of Income (Verified Profile)',
            filled: true,
            fillColor: Color(0xFFEFEFEF),
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _monthlyExpensesController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(_recalculateNetTakeHome),
          decoration: const InputDecoration(
            labelText: 'Monthly Expenses',
            prefixText: '₱ ',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _netTakeHomePayController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Net Take Home Pay',
            prefixText: '₱ ',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _totalShareCapitalController,
          readOnly: true,
          decoration: const InputDecoration(
            labelText: 'Verified Share Capital (Ledger)',
            filled: true,
            fillColor: Color(0xFFEFEFEF),
            border: OutlineInputBorder(),
            prefixText: '₱ ',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _totalSavingsController,
          readOnly: true,
          decoration: const InputDecoration(
            labelText: 'Verified Savings Balance (Ledger)',
            filled: true,
            fillColor: Color(0xFFEFEFEF),
            border: OutlineInputBorder(),
            prefixText: '₱ ',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _previousLoanBalController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
          ],
          decoration: const InputDecoration(
            labelText: 'Previous Loan Balance to Offset (if renewal)',
            prefixText: '₱ ',
            border: OutlineInputBorder(),
          ),
        ),
        if (_requirementControllers.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text(
            'Supporting Requirements',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: Color(0xFF007A5E),
            ),
          ),
          const SizedBox(height: 8),
          for (final entry in _requirementControllers.entries) ...[
            TextField(
              controller: entry.value,
              decoration: InputDecoration(
                labelText: entry.key,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
          ],
        ],
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => setState(() => _step = 0),
                child: const Text('Back'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: () {
                  if (_validateStep2()) setState(() => _step = 2);
                },
                child: const Text('Review'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStep3() {
    final product = _selectedProduct!;
    final amount = double.tryParse(_amountController.text.trim()) ??
        product.minimumAmount;
    final prevBalance =
        double.tryParse(_previousLoanBalController.text.trim()) ?? 0;
    final computation = ClaseccoLoanCalculator.computeLoan(
      productName: product.name,
      loanAmount: amount,
      termMonths: _selectedTermMonths,
      fallbackMonthlyRate: product.interestRate,
      previousLoanBalance: prevBalance,
    );
    final coMakersNeeded = _requiredCoMakerCount(product, amount);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Step 3: Loan Computation & Promissory Review',
          style: TextStyle(
            fontFamily: 'Outfit',
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Co-Maker's Statement",
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: Color(0xFF007A5E),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  coMakersNeeded == 0
                      ? 'No co-maker required for this application under CLASECCO 2026 policy.'
                      : 'Requires $coMakersNeeded co-maker${coMakersNeeded > 1 ? 's' : ''} (max 2 borrowers per co-maker).',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF4C5549),
                  ),
                ),
                if (coMakersNeeded >= 1) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: _coMakerNameController,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Co-Maker 1 Full Name',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
                if (coMakersNeeded >= 2) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: _coMaker2NameController,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Co-Maker 2 Full Name',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
                if (coMakersNeeded >= 1) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: _coMakerAmountController,
                    readOnly: true,
                    decoration: const InputDecoration(
                      labelText: 'Guaranteed Loan Amount',
                      prefixText: '₱ ',
                      filled: true,
                      fillColor: Color(0xFFEFEFEF),
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Deductions & Net Proceeds (Official Check)',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: Color(0xFF007A5E),
                  ),
                ),
                const Divider(),
                _summaryRow(
                  'Loan Amount Applied',
                  ClaseccoSecurity.formatPeso(computation.principal),
                ),
                if (computation.previousLoanBalance > 0)
                  _summaryRow(
                    'Less: Previous Loan Bal.',
                    ClaseccoSecurity.formatPeso(computation.previousLoanBalance),
                  ),
                if (computation.upfrontInterestDeduction > 0)
                  _summaryRow(
                    'Less: Upfront Interest',
                    ClaseccoSecurity.formatPeso(
                      computation.upfrontInterestDeduction,
                    ),
                  ),
                if (computation.notarialFee > 0)
                  _summaryRow(
                    'Less: Notarial Fee',
                    ClaseccoSecurity.formatPeso(computation.notarialFee),
                  ),
                if (computation.serviceFee > 0)
                  _summaryRow(
                    'Less: Service Fee',
                    ClaseccoSecurity.formatPeso(computation.serviceFee),
                  ),
                if (computation.shareDeduction > 0)
                  _summaryRow(
                    'Less: Share Capital (2%)',
                    ClaseccoSecurity.formatPeso(computation.shareDeduction),
                  ),
                if (computation.savingsDeduction > 0)
                  _summaryRow(
                    'Less: Savings (1% + ₱100)',
                    ClaseccoSecurity.formatPeso(computation.savingsDeduction),
                  ),
                if (computation.lpfDeduction > 0)
                  _summaryRow(
                    'Less: LPF (${computation.rule.lpfNote})',
                    ClaseccoSecurity.formatPeso(computation.lpfDeduction),
                  ),
                const Divider(),
                _summaryRow(
                  'Total Deductions',
                  ClaseccoSecurity.formatPeso(computation.totalDeduction),
                ),
                _summaryRow(
                  'Net Check Proceeds',
                  ClaseccoSecurity.formatPeso(computation.netProceeds),
                  bold: true,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Monthly & Quincenal Billing Summary',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: Color(0xFF007A5E),
                  ),
                ),
                const Divider(),
                _summaryRow('Loan Purpose', _loanPurposeController.text.trim()),
                _summaryRow(
                  'Total Interest',
                  ClaseccoSecurity.formatPeso(computation.totalInterest),
                ),
                _summaryRow(
                  'Total Loan Payable',
                  ClaseccoSecurity.formatPeso(computation.totalPayableAmount),
                ),
                _summaryRow(
                  'Principal / Month',
                  ClaseccoSecurity.formatPeso(computation.principalPerMonth),
                ),
                _summaryRow(
                  'Interest / Month',
                  ClaseccoSecurity.formatPeso(computation.interestPerMonth),
                ),
                _summaryRow(
                  'Monthly Share Build-up',
                  ClaseccoSecurity.formatPeso(computation.monthlyShare),
                ),
                _summaryRow(
                  'Monthly Savings Build-up',
                  ClaseccoSecurity.formatPeso(computation.monthlySavings),
                ),
                const Divider(),
                _summaryRow(
                  'Total Payable / Month',
                  ClaseccoSecurity.formatPeso(computation.totalPayablePerMonth),
                  bold: true,
                ),
                _summaryRow(
                  'Total Payable / Quincena',
                  ClaseccoSecurity.formatPeso(
                    computation.totalPayablePerQuincena,
                  ),
                  bold: true,
                ),
                _summaryRow(
                  'Term',
                  '${computation.termMonths} mos (${computation.termQuincenas} quincenas)',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        CheckboxListTile(
          value: _promissoryAccepted,
          onChanged: (val) =>
              setState(() => _promissoryAccepted = val ?? false),
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text(
            'Promissory Note & RA 10173 Acknowledgment',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
          ),
          subtitle: const Text(
            'I authorize CLASECCO payroll/settlement deductions, acknowledge the 5-day grace period and late fee terms, and understand loan proceeds are released exclusively via Official Cooperative Check.',
            style: TextStyle(fontSize: 11.5),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _submitting ? null : () => setState(() => _step = 1),
                child: const Text('Back'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: _submitting ? null : _submitApplication,
                child: _submitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Confirm & submit'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _summaryRow(String label, String value, {bool bold = false}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 5,
              child: Text(
                label,
                style: const TextStyle(color: Color(0xFF70796D), fontSize: 13),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 6,
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: TextStyle(
                  fontWeight: bold ? FontWeight.bold : FontWeight.w600,
                  fontSize: 13,
                  color: bold ? const Color(0xFF172014) : null,
                ),
              ),
            ),
          ],
        ),
      );

  Widget _buildError() => Card(
        color: const Color(0xFFFEF2F2),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'The application request failed.\n$_error',
            style: const TextStyle(color: Color(0xFF991B1B)),
          ),
        ),
      );

  Widget _buildSuccess(MemberLoanApplication application) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.check_circle_outline,
                    size: 56,
                    color: Color(0xFF2A7C13),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Application submitted',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Reference: ${application.id}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Your CLASECCO loan computation and billing schedule have been queued for Loan Officer, Accounting, Bookkeeping, and Head Admin review. Approved proceeds are released via Official Cooperative Check (Mon–Fri, 9 AM–2 PM).',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF4C5549), fontSize: 13),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Return to Dashboard'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}
