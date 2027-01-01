import 'package:flutter/material.dart';
import 'nutra_login_screen.dart';

/// Trainer login — redirects to the unified multi-account login.
/// Role filtering (nutratrainer) is handled inside [NutraLoginScreen].
class NutraTrainerLoginScreen extends StatelessWidget {
  const NutraTrainerLoginScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return const NutraLoginScreen();
  }
}
