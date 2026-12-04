import 'package:flutter/material.dart';

/// Staff profile details are server-authoritative.
///
/// The cooperative API does not expose an employee profile endpoint for the
/// mobile client yet, so this screen must not display fabricated identity or
/// contact details.
class HeadAdminProfileScreen extends StatelessWidget {
  const HeadAdminProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Head Admin Profile')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          Card(
            child: ListTile(
              leading: CircleAvatar(child: Icon(Icons.person)),
              title: Text('Head Administrator'),
              subtitle: Text('Profile details are not available from the server yet.'),
              isThreeLine: false,
            ),
          ),
          Card(
            child: ListTile(
              leading: Icon(Icons.verified_user_outlined),
              title: Text('Account Status'),
              subtitle: Text('Managed by the cooperative server.'),
            ),
          ),
        ],
      ),
    );
  }
}
