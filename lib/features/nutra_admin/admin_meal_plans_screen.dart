import 'package:flutter/material.dart';

import '../nutra_meal_plans/meal_plans_workspace.dart';
import 'admin_navigation.dart';

/// Admin Meal Plans module hosting Plans, Assigned, Logs, and Foods tabs.
class AdminMealPlansScreen extends StatelessWidget {
  final int initialTab;

  const AdminMealPlansScreen({super.key, this.initialTab = 0});

  @override
  Widget build(BuildContext context) {
    return MealPlansWorkspace(
      isTrainer: false,
      initialTab: initialTab,
      drawer: const NutraAdminDrawer(currentRoute: 'Meal Plans'),
    );
  }
}
