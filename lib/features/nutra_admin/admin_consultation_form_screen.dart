import 'package:flutter/material.dart';
import '../nutra_member/assessment_form_screen.dart';

class AdminConsultationFormScreen extends StatelessWidget {
  final String userId;
  final String userName;
  final String? userEmail;
  final String? userPhone;
  final bool isAdminView;
  final ConsultationFetcher? onFetchConsultation;
  final ConsultationSaver? onSaveConsultation;

  const AdminConsultationFormScreen({
    super.key,
    required this.userId,
    required this.userName,
    this.userEmail,
    this.userPhone,
    this.isAdminView = true,
    this.onFetchConsultation,
    this.onSaveConsultation,
  });

  @override
  Widget build(BuildContext context) {
    return AssessmentFormScreen(
      userIdOverride: userId,
      initialUserOverride: {
        '_id': userId,
        'name': userName,
        if (userEmail != null && userEmail!.isNotEmpty) 'email': userEmail,
        if (userPhone != null && userPhone!.isNotEmpty)
          'phoneNumber': userPhone,
      },
      canEdit: true,
      title: 'Patient Assessment Form',
      previousButtonLabel: 'Back',
      nextButtonLabel: 'Next',
      submitButtonLabel: 'Save Assessment Form',
      onFetchConsultation: onFetchConsultation,
      onSaveConsultation: onSaveConsultation,
    );
  }
}
