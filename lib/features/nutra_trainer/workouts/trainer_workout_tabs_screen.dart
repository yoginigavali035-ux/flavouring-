import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import '../trainer_navigation.dart';
import '../trainer_bottom_nav.dart';
import 'trainer_workout_plans_tab.dart';
import 'trainer_workout_library_tab.dart';

class TrainerWorkoutTabsScreen extends StatefulWidget {
  const TrainerWorkoutTabsScreen({super.key});

  @override
  State<TrainerWorkoutTabsScreen> createState() => _TrainerWorkoutTabsScreenState();
}

class _TrainerWorkoutTabsScreenState extends State<TrainerWorkoutTabsScreen> with SingleTickerProviderStateMixin {
  static const _teal = Color(BrandHex.staff);
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFf8fafc),
      drawer: const NutraTrainerDrawer(currentRoute: 'WorkoutPlans'),
      bottomNavigationBar: const TrainerBottomNav(activeIndex: 0),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: Color(0xFF0f172a)),
        title: const Text('Workout Management', style: TextStyle(color: Color(0xFF0f172a), fontWeight: FontWeight.bold, fontSize: 18)),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(70),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: const Color(0xFFf1f5f9),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFe2e8f0)),
            ),
            child: TabBar(
              controller: _tabController,
              indicatorSize: TabBarIndicatorSize.tab,
              dividerColor: Colors.transparent,
              indicator: BoxDecoration(
                color: _teal,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [BoxShadow(color: _teal.withValues(alpha: 0.3), blurRadius: 8, offset: const Offset(0, 4))],
              ),
              labelColor: Colors.white,
              unselectedLabelColor: const Color(0xFF64748b),
              labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              tabs: const [
                Tab(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.fitness_center_rounded, size: 18),
                        SizedBox(width: 6),
                        Text('Workout Plans'),
                      ],
                    ),
                  ),
                ),
                Tab(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.library_books_rounded, size: 18),
                        SizedBox(width: 6),
                        Text('Workout Library'),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        physics: const NeverScrollableScrollPhysics(), // Ensures smooth sub-scroll handling
        children: const [
          TrainerWorkoutPlansTab(),
          TrainerWorkoutLibraryTab(),
        ],
      ),
    );
  }
}
