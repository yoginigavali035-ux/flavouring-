import 'package:flutter/material.dart';
import 'package:nutraite/core/extensions/string_extension.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import 'package:provider/provider.dart';

class NutraMemberLoginScreen extends StatelessWidget {
  NutraMemberLoginScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    return Scaffold(
      appBar: AppBar(title: Text('Member Login'.t)),
      body: Center(child: Text('Member Login Form Coming Soon'.t)),
    );
  }
}
