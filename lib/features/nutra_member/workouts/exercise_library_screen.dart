import 'package:flutter/material.dart';
import 'workout_plan_screen.dart';

class ExerciseLibraryScreen extends StatelessWidget {
  const ExerciseLibraryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const WorkoutPlanScreen(initialTab: 2);
  }
}
