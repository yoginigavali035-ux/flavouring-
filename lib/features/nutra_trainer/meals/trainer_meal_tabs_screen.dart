import 'package:flutter/material.dart';

import '../../nutra_meal_plans/meal_plans_workspace.dart';
import '../trainer_bottom_nav.dart';
import '../trainer_navigation.dart';

/// Trainer Meal Plans module hosting Plans, Assigned, Logs, and Foods tabs.
class TrainerMealTabsScreen extends StatelessWidget {
  final int initialTab;

  const TrainerMealTabsScreen({super.key, this.initialTab = 0});

  @override
  Widget build(BuildContext context) {
    return MealPlansWorkspace(
      isTrainer: true,
      initialTab: initialTab,
      drawer: const NutraTrainerDrawer(currentRoute: 'MealPlans'),
      bottomNavigationBar: const TrainerBottomNav(activeIndex: 1),
    );
  }
}
