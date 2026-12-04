import 'dart:convert';

import 'package:flutter/material.dart';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mais_coop_app/core/network/api_config.dart';
import '../../../../app/dependency_injection.dart';
import '../../../../app/router.dart' show performSafeLogout;
import '../../../../core/network/api_exception.dart';
import '../../domain/entities/member_workspace_entities.dart';
import '../../domain/repositories/member_repository.dart';

import '../widgets/member_header.dart';
import '../widgets/member_bottom_nav_bar.dart';

class LoanConsultationScreen extends StatefulWidget {
  const LoanConsultationScreen({super.key});

  @override
  State<LoanConsultationScreen> createState() => _LoanConsultationScreenState();
}

class _LoanConsultationScreenState extends State<LoanConsultationScreen> {
  final _dateController = TextEditingController(text: 'mm/dd/yyyy');
  final _timeController = TextEditingController(text: 'Select Time');
  final _reasonController = TextEditingController();
  bool _loading = true;
  String? _eligibilityError;
  MemberEligibilityAssessment? _assessment;

  @override
  void initState() {
    super.initState();
    _loadEligibility();
  }

  Future<void> _loadEligibility() async {
    setState(() {
      _loading = true;
      _eligibilityError = null;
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
        _eligibilityError = error.toString();
        _loading = false;
      });
      if (error is ApiException && error.statusCode == 401) {
        await performSafeLogout(context);
      }
    }
  }

  @override
  void dispose() {
    _dateController.dispose();
    _timeController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  Future<void> _selectDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 1)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 90)),
    );
    if (picked != null) {
      setState(() {
        _dateController.text =
            '${picked.month.toString().padLeft(2, '0')}/${picked.day.toString().padLeft(2, '0')}/${picked.year}';
      });
    }
  }

  Future<void> _selectTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 9, minute: 0),
    );
    if (picked != null) {
      setState(() {
        _timeController.text = picked.format(context);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7F4),
      body: Column(
        children: [
          const MemberHeader(memberName: 'Name Member', roleName: 'Position'),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Row(
                      children: const [
                        Icon(
                          Icons.arrow_back,
                          size: 18,
                          color: Color(0xFF172014),
                        ),
                        SizedBox(width: 6),
                        Text(
                          'Back to Financial Services',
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
                  const Text(
                    'Eligibility Check',
                    style: TextStyle(
                      fontFamily: 'Open Sans',
                      fontSize: 12,
                      color: Color(0xFF4C5549),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20.0),
                      border: Border.all(
                        color: const Color(0xFFD7DED3),
                        width: 1.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.04),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    padding: const EdgeInsets.all(20.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Book For Loan Consultation',
                          style: TextStyle(
                            fontFamily: 'Outfit',
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF172014),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _loading
                              ? 'Loading the member-specific assessment...'
                              : _eligibilityError ??
                                    _assessment?.message ??
                                    'No eligibility assessment is available.',
                          style: TextStyle(
                            fontFamily: 'Open Sans',
                            fontSize: 12,
                            color: Color(0xFF4C5549),
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          _loading
                              ? 'Assessment status: Loading'
                              : 'Assessment status: ${_assessment?.status ?? 'Unavailable'}',
                          style: TextStyle(
                            fontFamily: 'Outfit',
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF2A7C13),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20.0),
                      border: Border.all(
                        color: const Color(0xFFD7DED3),
                        width: 1.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.04),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    padding: const EdgeInsets.all(20.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Schedule Appointment',
                          style: TextStyle(
                            fontFamily: 'Outfit',
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF172014),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Select Date:',
                                    style: TextStyle(
                                      fontFamily: 'Open Sans',
                                      fontSize: 12,
                                      color: Color(0xFF4C5549),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  TextField(
                                    controller: _dateController,
                                    readOnly: true,
                                    onTap: _selectDate,
                                    decoration: InputDecoration(
                                      suffixIcon: const Icon(
                                        Icons.calendar_today,
                                        size: 18,
                                        color: Color(0xFF70796D),
                                      ),
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 12,
                                          ),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Select Time:',
                                    style: TextStyle(
                                      fontFamily: 'Open Sans',
                                      fontSize: 12,
                                      color: Color(0xFF4C5549),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  TextField(
                                    controller: _timeController,
                                    readOnly: true,
                                    onTap: _selectTime,
                                    decoration: InputDecoration(
                                      suffixIcon: const Icon(
                                        Icons.access_time,
                                        size: 18,
                                        color: Color(0xFF70796D),
                                      ),
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 12,
                                          ),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Reason For Appointment:',
                          style: TextStyle(
                            fontFamily: 'Open Sans',
                            fontSize: 12,
                            color: Color(0xFF4C5549),
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _reasonController,
                          maxLines: 2,
                          decoration: InputDecoration(
                            hintText: 'Briefly state consultation purpose',
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: ElevatedButton(
                            onPressed: () async {
                              if (_loading || _assessment?.eligible != true) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Appointment booking is unavailable until cooperative eligibility policy is confirmed.',
                                    ),
                                    backgroundColor: Color(0xFFC62828),
                                  ),
                                );
                                return;
                              }
                              if (_dateController.text == 'mm/dd/yyyy' ||
                                  _timeController.text == 'Select Time' ||
                                  _reasonController.text.trim().isEmpty) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Select a date and time and enter the appointment reason.',
                                    ),
                                  ),
                                );
                                return;
                              }
                              final preferences =
                                  await SharedPreferences.getInstance();
                              final token = preferences.getString(
                                'auth_access_token',
                              );
                              final dateParts = _dateController.text.split('/');
                              final isoDate = dateParts.length == 3
                                  ? '${dateParts[2]}-${dateParts[0].padLeft(2, '0')}-${dateParts[1].padLeft(2, '0')}'
                                  : _dateController.text;
                              final response = await http.post(
                                Uri.parse(
                                  '${ApiConfig.baseUrl}/api/cooperative/appointments',
                                ),
                                headers: {
                                  'Content-Type': 'application/json',
                                  'Authorization': 'Bearer ${token ?? ''}',
                                },
                                body: jsonEncode({
                                  'appointmentDate': isoDate,
                                  'startTime': _timeController.text,
                                  'endTime': _timeController.text,
                                  'notes': _reasonController.text.trim(),
                                  'requestedLoanAmount': 0,
                                }),
                              );
                              final saved = response.statusCode == 201;
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    saved
                                        ? 'Consultation appointment submitted.'
                                        : 'The selected appointment slot could not be saved.',
                                  ),
                                  backgroundColor: saved
                                      ? const Color(0xFF2A7C13)
                                      : const Color(0xFFC62828),
                                ),
                              );
                              if (saved) Navigator.pop(context);
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF76C457),
                              foregroundColor: const Color(0xFF172014),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: const Text(
                              'Confirm Consultation Booking',
                              style: TextStyle(
                                fontFamily: 'Open Sans',
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: MemberBottomNavBar(
        selectedIndex: 1,
        onItemTapped: (index) {
          Navigator.pop(context, index);
        },
      ),
    );
  }
}
