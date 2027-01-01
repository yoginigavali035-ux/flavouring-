import 'package:flutter/material.dart';
import 'workout_plan_screen.dart';

class WorkoutHistoryScreen extends StatelessWidget {
  const WorkoutHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const WorkoutPlanScreen(initialTab: 3);
  }
}
