import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../providers/auth_provider.dart';

/// "Privacy policy" and "Delete account" links shown above Logout in every
/// role's menu. Google Play requires both to be reachable inside the app.
class AccountPolicyLinks extends StatelessWidget {
  const AccountPolicyLinks({super.key, this.color = const Color(0xFF475569)});

  static const String privacyPolicyUrl = Brand.privacyPolicyUrl;
  static const String accountDeletionUrl = Brand.accountDeletionUrl;
  static const String supportEmail = Brand.supportEmail;

  final Color color;

  @override
  Widget build(BuildContext context) {
    final style = TextButton.styleFrom(
      foregroundColor: color,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      minimumSize: const Size(0, 36),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
    );
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 4,
      children: [
        TextButton.icon(
          style: style,
          icon: const Icon(Icons.privacy_tip_outlined, size: 16),
          label: const Text('Privacy policy'),
          onPressed: () => _open(context, privacyPolicyUrl),
        ),
        TextButton.icon(
          style: style,
          icon: const Icon(Icons.person_remove_outlined, size: 16),
          label: const Text('Delete account'),
          onPressed: () => showDeleteAccountRequest(context),
        ),
      ],
    );
  }

  static Future<void> _open(BuildContext context, String url) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)
        .catchError((_) => false);
    if (!ok) {
      messenger?.showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text('Could not open $url'),
      ));
    }
  }

  /// Explains how deletion works and lets the user send the request by email
  /// (prefilled with their login details) or open the web page.
  static Future<void> showDeleteAccountRequest(BuildContext context) {
    final user = Provider.of<AuthProvider>(context, listen: false).nutraUser ?? const {};
    String field(List<String> keys) {
      for (final key in keys) {
        final value = user[key]?.toString().trim() ?? '';
        if (value.isNotEmpty) return value;
      }
      return '-';
    }

    final name = field(['fullName', 'name']);
    final email = field(['email']);
    final phone = field(['phoneNumber', 'phone', 'mobile']);
    final role = field(['role', 'authority']);
    final organization = field(['organizationName', 'companyName', 'orgName']);

    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete account'),
        content: const SingleChildScrollView(
          child: Text(
            'You can ask for your ${Brand.appName} account and the personal data kept with it '
            'to be deleted permanently.\n\n'
            'Send the request below. Once it is verified, the account is deleted and '
            'you can no longer log in.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              _open(context, accountDeletionUrl);
            },
            child: const Text('Web page'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFE11D48)),
            onPressed: () async {
              Navigator.of(dialogContext).pop();
              final body = 'Please delete my ${Brand.appName} account and its data.\n\n'
                  'Name: $name\nEmail: $email\nPhone: $phone\nRole: $role\nClinic: $organization\n';
              final uri = Uri(
                scheme: 'mailto',
                path: supportEmail,
                query: _encodeQuery({'subject': '${Brand.appName} account deletion request', 'body': body}),
              );
              final messenger = ScaffoldMessenger.maybeOf(context);
              final ok = await launchUrl(uri).catchError((_) => false);
              if (!ok) {
                messenger?.showSnackBar(const SnackBar(
                  behavior: SnackBarBehavior.floating,
                  duration: Duration(seconds: 8),
                  content: Text('No email app found. Email $supportEmail with your name and login, '
                      'or use the web page at ${accountDeletionUrl}.'),
                ));
              }
            },
            child: const Text('Email request'),
          ),
        ],
      ),
    );
  }

  // Uri's queryParameters encodes spaces as "+", which mail apps show as-is.
  static String _encodeQuery(Map<String, String> params) =>
      params.entries.map((e) => '${e.key}=${Uri.encodeComponent(e.value)}').join('&');
}
