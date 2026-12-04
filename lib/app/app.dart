import 'package:flutter/material.dart';

import 'router.dart';
import 'presentation/theme.dart';

class MaisCoopApp extends StatelessWidget {
  const MaisCoopApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'MAIS COOP',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      routerConfig: globalRouter,
    );
  }
}
