import 'package:flutter/material.dart';
import 'water_tracker_screen.dart';

class ActivityLogScreen extends StatelessWidget {
  const ActivityLogScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const WaterTrackerScreen(initialTab: 1);
  }
}
