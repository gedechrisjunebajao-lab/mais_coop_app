import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../loan_officer/data/loan_application_store.dart';

class MemberNotificationsScreen extends StatefulWidget {
  const MemberNotificationsScreen({super.key});

  @override
  State<MemberNotificationsScreen> createState() => _MemberNotificationsScreenState();
}

class _MemberNotificationsScreenState extends State<MemberNotificationsScreen> {
  String _recipientId = '';
  @override
  void initState() {
    super.initState();
    loanAppStore.addListener(_onStoreChanged);
    _loadRecipient();
  }

  Future<void> _loadRecipient() async {
    final preferences = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _recipientId =
          preferences.getString('auth_user_id') ?? '';
    });
  }

  @override
  void dispose() {
    loanAppStore.removeListener(_onStoreChanged);
    super.dispose();
  }

  void _onStoreChanged() {
    if (mounted) setState(() {});
  }

  void _openDetail(NotificationModel item) {
    loanAppStore.markNotificationAsRead(item.id);
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(item.title, style: const TextStyle(fontFamily: 'Outfit', fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(item.timestamp, style: const TextStyle(fontFamily: 'Open Sans', fontSize: 11, color: Color(0xFF70796D))),
            const SizedBox(height: 12),
            Text(item.message, style: const TextStyle(fontFamily: 'Open Sans', fontSize: 14, color: Color(0xFF172014), height: 1.4)),
            if (item.applicationId != null) ...[
              const SizedBox(height: 16),
              const Text('Official Receipt / Passbook Record updated successfully.', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF007A5E))),
            ],
          ],
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF76C457),
              foregroundColor: const Color(0xFF172014),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final notifs = _recipientId.isEmpty
        ? const <NotificationModel>[]
        : loanAppStore.getNotificationsFor(_recipientId);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Member Notifications & Releases', style: TextStyle(fontFamily: 'Outfit', fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF172014))),
              TextButton(
                onPressed: () {
                  for (var n in notifs) {
                    loanAppStore.markNotificationAsRead(n.id);
                  }
                },
                child: const Text('Mark all as read', style: TextStyle(fontFamily: 'Open Sans', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF2A7C13))),
              ),
            ],
          ),
        ),
        Expanded(
          child: notifs.isEmpty
              ? const Center(child: Text('No new notifications.'))
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: notifs.length,
                  itemBuilder: (context, index) {
                    final item = notifs[index];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: InkWell(
                        onTap: () => _openDetail(item),
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: item.isRead ? Colors.white : const Color(0xFFEFF8E9),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: item.isRead ? const Color(0xFFD7DED3) : const Color(0xFF76C457),
                              width: item.isRead ? 1.0 : 1.5,
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: item.isRead ? const Color(0xFFEEF1EC) : const Color(0xFF2A7C13),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.account_balance_wallet,
                                  size: 18,
                                  color: item.isRead ? const Color(0xFF4C5549) : Colors.white,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: Text(
                                            item.title,
                                            style: TextStyle(
                                              fontFamily: 'Outfit',
                                              fontWeight: item.isRead ? FontWeight.w600 : FontWeight.bold,
                                              fontSize: 14,
                                              color: const Color(0xFF172014),
                                            ),
                                          ),
                                        ),
                                        if (!item.isRead)
                                          Container(
                                            width: 8,
                                            height: 8,
                                            decoration: const BoxDecoration(
                                              color: Color(0xFF2A7C13),
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      item.message,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontFamily: 'Open Sans',
                                        fontSize: 12,
                                        color: Color(0xFF4C5549),
                                        height: 1.3,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      item.timestamp,
                                      style: const TextStyle(
                                        fontFamily: 'Open Sans',
                                        fontSize: 10,
                                        color: Color(0xFF70796D),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
