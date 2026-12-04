import 'package:flutter/material.dart';
import '../../domain/entities/member_entity.dart';

class MemberProfileScreen extends StatefulWidget {
  final MemberEntity? member;

  const MemberProfileScreen({super.key, this.member});

  @override
  State<MemberProfileScreen> createState() => _MemberProfileScreenState();
}

class _MemberProfileScreenState extends State<MemberProfileScreen> {
  late final TextEditingController _nameController;
  late final TextEditingController _memberIdController;
  late final TextEditingController _emailController;
  late final TextEditingController _phoneController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _memberIdController = TextEditingController();
    _emailController = TextEditingController();
    _phoneController = TextEditingController();
    _updateProfileControllers(widget.member);
  }

  @override
  void didUpdateWidget(covariant MemberProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.member?.id != widget.member?.id) {
      _updateProfileControllers(widget.member);
    }
  }

  void _updateProfileControllers(MemberEntity? member) {
    _nameController.text = member?.fullName ?? 'Member';
    _memberIdController.text = member?.accountNumber ?? '';
    _emailController.text = member?.email ?? '';
    _phoneController.text = member?.phoneNumber ?? '';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _memberIdController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  void _showLightboxPreview() {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.black.withValues(alpha: 0.9),
        insetPadding: EdgeInsets.zero,
        child: Stack(
          alignment: Alignment.center,
          children: [
            InteractiveViewer(
              child: Container(
                width: 280,
                height: 280,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFF2A7C13),
                ),
                child: const Center(
                  child: Icon(Icons.person, size: 140, color: Colors.white),
                ),
              ),
            ),
            Positioned(
              top: 40,
              right: 20,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white, size: 28),
                onPressed: () => Navigator.pop(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'My Profile',
                style: TextStyle(fontFamily: 'Outfit', fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF172014)),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Center(
            child: Column(
              children: [
                GestureDetector(
                  onTap: _showLightboxPreview,
                  child: Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF2A7C13),
                      border: Border.all(color: Colors.white, width: 3),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.1),
                          blurRadius: 8,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: const Center(
                      child: Icon(Icons.person, size: 52, color: Colors.white),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFD7DED3)),
            ),
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildField('Full Name', _nameController, false),
                const Divider(height: 24, color: Color(0xFFD7DED3)),
                _buildField('Member ID', _memberIdController, false),
                const Divider(height: 24, color: Color(0xFFD7DED3)),
                _buildField('Email Address', _emailController, false),
                const Divider(height: 24, color: Color(0xFFD7DED3)),
                _buildField('Phone Number', _phoneController, false),
              ],
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildField(String label, TextEditingController controller, bool editable) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontFamily: 'Open Sans', fontSize: 12, color: Color(0xFF70796D))),
        const SizedBox(height: 4),
        editable
            ? TextField(
                controller: controller,
                decoration: InputDecoration(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              )
            : Text(
                controller.text,
                style: const TextStyle(
                  fontFamily: 'Open Sans',
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF172014),
                ),
              ),
      ],
    );
  }
}
