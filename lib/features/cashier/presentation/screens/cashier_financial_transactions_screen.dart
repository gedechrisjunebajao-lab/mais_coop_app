import 'package:flutter/material.dart';

import '../../../treasury/presentation/screens/cocix_workspace_screen.dart';
import '../../../treasury/presentation/screens/vtx_workspace_screen.dart';

class CashierFinancialTransactionsScreen extends StatelessWidget {
  const CashierFinancialTransactionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: const [
          Material(
            color: Color(0xFFF5F7F4),
            child: TabBar(
              labelColor: Color(0xFF2A7C13),
              unselectedLabelColor: Color(0xFF4C5549),
              indicatorColor: Color(0xFF2A7C13),
              tabs: [
                Tab(text: 'Vouchers (VTX)'),
                Tab(text: 'Checks (COCIX)'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                VtxWorkspaceScreen(embedded: true),
                CocixWorkspaceScreen(embedded: true),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
