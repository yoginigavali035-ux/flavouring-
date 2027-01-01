import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/providers/auth_provider.dart';
import 'admin_bottom_nav.dart';
import 'admin_navigation.dart';
import 'classes/classes_api.dart';
import 'classes/classes_tab.dart';
import 'ui/admin_ui.dart';

/// Admin → Classes. Class attendance lives in the separate global
/// Attendance module, not here.
class AdminClassesScreen extends StatefulWidget {
  const AdminClassesScreen({super.key, this.api = const ClassesApi()});

  final ClassesApi api;

  @override
  State<AdminClassesScreen> createState() => _AdminClassesScreenState();
}

class _AdminClassesScreenState extends State<AdminClassesScreen> {
  final _reload = ValueNotifier<int>(0);

  @override
  void dispose() {
    _reload.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return Scaffold(
      backgroundColor: AdminTokens.background,
      drawer: const NutraAdminDrawer(currentRoute: 'Classes'),
      bottomNavigationBar: wide ? null : const AdminBottomNav(activeIndex: -1),
      appBar: AdminHeader(
        title: 'Classes',
        refreshKey: const ValueKey('classes-refresh'),
        onRefresh: () => _reload.value++,
      ),
      body: ClassesTab(api: widget.api, reload: _reload),
    );
  }
}
