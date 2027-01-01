import 'package:nutraite/core/brand/brand.dart';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/providers/auth_provider.dart';
import '../nutra_admin/admin_dashboard.dart';
import '../nutra_member/member_dashboard.dart';
import '../nutra_trainer/trainer_dashboard.dart';
import '../nutra_receptionist/receptionist_shell_screen.dart';

class NutraLoginScreen extends StatefulWidget {
  const NutraLoginScreen({Key? key}) : super(key: key);

  @override
  State<NutraLoginScreen> createState() => _NutraLoginScreenState();
}

class _NutraLoginScreenState extends State<NutraLoginScreen> with SingleTickerProviderStateMixin {
  int _step = 1;
  final _identifierController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _showPassword = false;
  bool _isLoading = false;
  bool _forgotLoading = false;
  
  List<dynamic> _accounts = [];
  dynamic _selectedAccount;

  @override
  void dispose() {
    _identifierController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLookup() async {
    final identifier = _identifierController.text.trim();
    if (identifier.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter email/username/phone')));
      return;
    }

    setState(() => _isLoading = true);
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final res = await authProvider.lookup(identifier);
    setState(() => _isLoading = false);

    if (res['success']) {
      final accounts = res['accounts'] as List;
      if (accounts.length == 1) {
        setState(() {
          _accounts = accounts;
          _selectedAccount = accounts[0];
          _step = 3;
        });
      } else {
        setState(() {
          _accounts = accounts;
          _step = 2;
        });
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res['error'] ?? 'Lookup failed')));
    }
  }

  Future<void> _handleLogin() async {
    final password = _passwordController.text;
    if (password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter your password')));
      return;
    }

    setState(() => _isLoading = true);
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    
    final identifier = _identifierController.text.trim();
    final accountId = _selectedAccount != null ? (_selectedAccount['accountId'] ?? _selectedAccount['_id'] ?? _selectedAccount['id']) : null;
    final authorityName = _selectedAccount != null ? (_selectedAccount['authorityName'] ?? _selectedAccount['authority']) : null;

    final res = await authProvider.login(
      password, 
      identifier: identifier,
      accountId: accountId,
      authorityName: authorityName?.toString(),
    );
    setState(() => _isLoading = false);

    if (res['success']) {
      final role = authProvider.currentRole ?? '';
      Widget nextScreen;
      if (role.contains('nutraadmin')) {
        CardPopEntrance.resetSession();
        nextScreen = const AdminDashboardScreen();
      } else if (role.contains('nutramember')) {
        nextScreen = const MemberDashboardScreen();
      } else if (role.contains('nutratrainer')) {
        nextScreen = const TrainerDashboardScreen();
      } else if (role.contains('nutrareceptionist')) {
        nextScreen = const ReceptionistShellScreen();
      } else {
        CardPopEntrance.resetSession();
        nextScreen = const AdminDashboardScreen(); // fallback
      }

      if (!context.mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => nextScreen),
        (route) => false,
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res['error'] ?? 'Login failed')));
    }
  }

  Future<void> _handleForgotPassword() async {
    final identifier = _identifierController.text.trim();
    if (identifier.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter your email or phone first')));
      return;
    }

    setState(() => _forgotLoading = true);
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final res = await authProvider.forgotPassword(identifier);
    setState(() => _forgotLoading = false);

    if (res['success']) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res['message'] ?? 'Password reset link sent!'), backgroundColor: Colors.green));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res['error'] ?? 'Failed to send reset link'), backgroundColor: Colors.red));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // Background Image
          Positioned.fill(
            child: Image.asset(
              Brand.loginBackgroundAsset,
              fit: BoxFit.cover,
            ),
          ),
          // Dark overlay for contrast
          Positioned.fill(
            child: Container(
              color: Colors.black.withValues(alpha: 0.3),
            ),
          ),
          // Top brand logo
          Positioned(
            top: 20,
            left: 0,
            right: 0,
            child: Center(
              child: SizedBox(
                width: 300,
                height: 300,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Image.asset(
                    Brand.fullLogoAsset,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
          ),
          // Content
          Align(
            alignment: const Alignment(0.0, 0.6),
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(left: 24.0, right: 24.0, top: 48.0, bottom: 48.0),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 420),
                    padding: const EdgeInsets.all(32),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.1),
                          blurRadius: 30,
                          spreadRadius: 5,
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildHeader(),
                        const SizedBox(height: 32),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 400),
                          switchInCurve: Curves.easeOut,
                          switchOutCurve: Curves.easeIn,
                          child: _step == 1
                              ? _buildStep1()
                              : _step == 2
                                  ? _buildStep2()
                                  : _buildStep3(),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Column(
      children: [

        const SizedBox(height: 20),
        const Text(
          'Welcome',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.bold,
            color: Colors.white,
            letterSpacing: 1.2,
          ),
        ),
      ],
    );
  }

  Widget _buildStep1() {
    return Column(
      key: const ValueKey(1),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildTextField(
          controller: _identifierController,
          hint: 'Email / Username / Phone',
          icon: Icons.person_outline,
          onSubmit: _handleLookup,
        ),
        const SizedBox(height: 24),
        _buildPrimaryButton(
          text: 'Continue',
          icon: Icons.arrow_forward_rounded,
          isLoading: _isLoading,
          onPressed: _handleLookup,
        ),
        const SizedBox(height: 16),
        Center(
          child: TextButton(
            onPressed: _forgotLoading ? null : _handleForgotPassword,
            child: Text(
              _forgotLoading ? 'Sending link...' : 'Forgot password?',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStep2() {
    return Column(
      key: const ValueKey(2),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Select Account',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white),
        ),
        const SizedBox(height: 8),
        Text(
          'Multiple profiles found. Choose one to continue.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: Colors.white.withValues(alpha: 0.8)),
        ),
        const SizedBox(height: 20),
        SizedBox(
          height: 220,
          child: ListView.separated(
            padding: EdgeInsets.zero,
            itemCount: _accounts.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final acc = _accounts[index];
              return InkWell(
                onTap: () {
                  setState(() {
                    _selectedAccount = acc;
                    _step = 3;
                  });
                },
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(BrandHex.staff),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.business, color: Colors.white, size: 20),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              acc['organizationName'] ?? 'Unknown Org',
                              style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 16),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              acc['authorityName'] ?? '',
                              style: TextStyle(fontSize: 13, color: Colors.white.withValues(alpha: 0.8)),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right, color: Colors.white70),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 20),
        TextButton.icon(
          onPressed: () => setState(() => _step = 1),
          icon: const Icon(Icons.arrow_back, color: Colors.white70, size: 16),
          label: const Text('Back to login', style: TextStyle(color: Colors.white70)),
        ),
      ],
    );
  }

  Widget _buildStep3() {
    return Column(
      key: const ValueKey(3),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_selectedAccount != null)
          Container(
            padding: const EdgeInsets.all(16),
            margin: const EdgeInsets.only(bottom: 24),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Signing in to',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white.withValues(alpha: 0.7), letterSpacing: 1),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _selectedAccount['organizationName'] ?? '',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _selectedAccount['authorityName'] ?? '',
                        style: const TextStyle(fontSize: 13, color: Color(BrandHex.staff), fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                if (_accounts.length > 1)
                  IconButton(
                    onPressed: () => setState(() => _step = 2),
                    icon: const Icon(Icons.edit, color: Colors.white70, size: 20),
                    tooltip: 'Change Account',
                  ),
              ],
            ),
          ),
        _buildTextField(
          controller: _passwordController,
          hint: 'Password',
          icon: Icons.lock_outline,
          isPassword: true,
          onSubmit: _handleLogin,
        ),
        const SizedBox(height: 24),
        _buildPrimaryButton(
          text: 'Sign In',
          icon: Icons.login,
          isLoading: _isLoading,
          onPressed: _handleLogin,
        ),
        const SizedBox(height: 16),
        Center(
          child: TextButton(
            onPressed: _forgotLoading ? null : _handleForgotPassword,
            child: Text(
              _forgotLoading ? 'Sending link...' : 'Forgot password?',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ],
    );
  }


  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    bool isPassword = false,
    required VoidCallback onSubmit,
  }) {
    return TextField(
      controller: controller,
      obscureText: isPassword && !_showPassword,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.6)),
        prefixIcon: Icon(icon, color: Colors.white.withValues(alpha: 0.8)),
        suffixIcon: isPassword
            ? IconButton(
                icon: Icon(_showPassword ? Icons.visibility_off : Icons.visibility, color: Colors.white.withValues(alpha: 0.8)),
                onPressed: () => setState(() => _showPassword = !_showPassword),
              )
            : null,
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.1),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(BrandHex.staff), width: 2),
        ),
      ),
      onSubmitted: (_) => onSubmit(),
    );
  }

  Widget _buildPrimaryButton({
    required String text,
    required IconData icon,
    required bool isLoading,
    required VoidCallback onPressed,
  }) {
    return ElevatedButton(
      onPressed: isLoading ? null : onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(BrandHex.staff),
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 18),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        elevation: 8,
        shadowColor: const Color(BrandHex.staff).withValues(alpha: 0.5),
      ),
      child: isLoading
          ? const SizedBox(height: 24, width: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: 1)),
                const SizedBox(width: 8),
                Icon(icon, size: 20),
              ],
            ),
    );
  }
}
