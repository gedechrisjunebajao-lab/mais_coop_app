import 'package:flutter/material.dart';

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
              title: Text('Avery Chen'),
              subtitle: Text('EMP-ADMIN-001\nHead Administrator'),
              isThreeLine: true,
            ),
          ),
          Card(
            child: ListTile(
              leading: Icon(Icons.verified_user_outlined),
              title: Text('Account Status'),
              subtitle: Text('Active'),
            ),
          ),
        ],
      ),
    );
  }
}
