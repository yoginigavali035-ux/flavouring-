import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/providers/auth_provider.dart';
import '../../video_call/in_app_video_call_screen.dart';
import '../../nutra_admin/admin_activity_log_screen.dart';
import '../../nutra_admin/admin_classes_screen.dart';
import '../../nutra_admin/admin_enquiries_screen.dart';
import '../../nutra_admin/admin_feedback_screen.dart';
import '../../nutra_admin/admin_meal_plans_screen.dart';
import '../../nutra_admin/admin_monitoring_screen.dart';
import '../../nutra_admin/admin_payments_screen.dart';
import '../../nutra_admin/admin_products_screen.dart';
import '../../nutra_admin/admin_renewal_requests_screen.dart';
import '../../nutra_admin/admin_sessions_screen.dart';
import '../../nutra_admin/admin_workout_plan_screen.dart';
import '../../nutra_receptionist/receptionist_enquiries_screen.dart';
import '../../nutra_receptionist/receptionist_followups_screen.dart';
import '../../nutra_trainer/activity/trainer_activity_log_screen.dart';
import '../../nutra_trainer/activity/trainer_monitoring_screen.dart';
import '../../nutra_trainer/appointments/trainer_appointments_screen.dart';
import '../../nutra_trainer/attendance/trainer_class_attendance_screen.dart';
import '../../nutra_trainer/meals/trainer_meal_tabs_screen.dart';
import '../../nutra_trainer/renewal/trainer_renewal_requests_screen.dart';
import '../../nutra_trainer/sessions/trainer_sessions_screen.dart';
import '../../nutra_trainer/transformations/trainer_transformations_screen.dart';
import '../../nutra_trainer/workouts/trainer_workout_tabs_screen.dart';
import '../classes/classes_screen.dart';
import '../feedback/feedback_screen.dart';
import '../health/health_screen.dart';
import '../membership/membership_screen.dart';
import '../nutrition/my_meal_plans_screen.dart';
import '../nutrition/nutrition_screen.dart';
import '../sessions/appointments_list_screen.dart';
import '../sessions/sessions_screen.dart';
import '../sessions/sessions_theme.dart';
import '../store/store_screen.dart';
import '../updates/transformations_screen.dart';
import '../water_tracker_screen.dart';
import '../workouts/workout_plan_screen.dart';

typedef NotificationUrlLauncher = Future<void> Function(String url);

/// Handles tapping any notification card or dashboard notification pop-up,
/// routing users across Member, Trainer, Admin, and Receptionist roles to the
/// relevant destination screen or video call link, or showing a full detail sheet.
class NotificationRouter {
  static const Color _forestGreen = Color(BrandHex.primary);
  static const Color _darkText = Color(BrandHex.ink);
  static const Color _mutedText = Color(BrandHex.inkMuted);
  static const Color _warmWhite = Color(0xFFFCFDF9);
  static const Color _sageBorder = Color(BrandHex.tint6);
  static const Color _paleSage = Color(BrandHex.tint1);

  /// Normalized lower-case user role string (`member`, `trainer`, `admin`, `receptionist`).
  static String resolveRole(BuildContext context, {String? roleOverride}) {
    final explicit = (roleOverride ?? '').trim().toLowerCase();
    if (explicit.isNotEmpty) return explicit;
    try {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final role =
          (auth.currentRole ??
                  auth.nutraUser?['role'] ??
                  auth.nutraUser?['authority'] ??
                  '')
              .toString()
              .trim()
              .toLowerCase();
      if (role.isNotEmpty) return role;
    } catch (_) {}
    return 'nutramember';
  }

  /// Extracts a video-coaching call URL if the notification points to a call.
  static String? extractVideoCallUrl(Map<String, dynamic> notification) {
    final actionUrl = (notification['actionUrl'] ?? '').toString().trim();
    if (actionUrl.isEmpty) return null;

    final match = RegExp(
      r'/nutra/video-coaching/([a-zA-Z0-9_-]+)',
      caseSensitive: false,
    ).firstMatch(actionUrl);
    if (match != null) {
      final sessionId = match.group(1) ?? '';
      if (sessionId.isNotEmpty) {
        return SessionsTheme.buildAppointmentJoinUrl(
          sessionId,
          responseData: {'url': actionUrl},
        );
      }
    }

    if (actionUrl.startsWith('http://') || actionUrl.startsWith('https://')) {
      final uri = Uri.tryParse(actionUrl);
      if (uri != null) {
        final host = uri.host.toLowerCase();
        if (host == 'localhost' || host == '127.0.0.1') {
          return 'https://acczite.in${uri.path}'
              '${uri.hasQuery ? '?${uri.query}' : ''}';
        }
        return actionUrl;
      }
    }
    return null;
  }

  /// Determines which tab to open on appointment screens from status/title text.
  ///
  /// Member `AppointmentsListScreen` tabs: 0=Scheduled, 1=Requests, 2=History.
  /// Provider (`Trainer` / `Admin`) tabs: 0=Pending, 1=Booked, 2=History.
  static int resolveAppointmentTab(
    Map<String, dynamic> notification, {
    required bool isProviderRole,
  }) {
    final title = (notification['title'] ?? '').toString().toLowerCase();
    final msg = (notification['message'] ?? '').toString().toLowerCase();
    final combined = '$title $msg';

    if (combined.contains('reject') ||
        combined.contains('cancel') ||
        combined.contains('expire')) {
      return 2;
    }
    if (isProviderRole) {
      if (combined.contains('accept') ||
          combined.contains('scheduled') ||
          combined.contains('started') ||
          combined.contains('booked')) {
        return 1;
      }
      return 0;
    } else {
      if (combined.contains('accept') ||
          combined.contains('scheduled') ||
          combined.contains('started')) {
        return 0;
      }
      if (combined.contains('request') || combined.contains('pending')) {
        return 1;
      }
      return 0;
    }
  }

  /// Concise affordance label displayed on notification cards & popups.
  static String actionLabelFor(Map<String, dynamic> notification) {
    final explicit = (notification['actionText'] ?? '').toString().trim();
    if (explicit.isNotEmpty) return explicit;

    final type = (notification['type'] ?? '').toString().toLowerCase();
    final title = (notification['title'] ?? '').toString().toLowerCase();
    final actionUrl = (notification['actionUrl'] ?? '')
        .toString()
        .toLowerCase();

    if (actionUrl.contains('/video-coaching/') ||
        title.contains('started') ||
        (notification['message'] ?? '').toString().toLowerCase().contains(
          'join the call',
        )) {
      return 'Join Call';
    }
    if (title.contains('appointment') || actionUrl.contains('appointment')) {
      return 'Open Appointments';
    }
    if (title.contains('session') || actionUrl.contains('session')) {
      return 'Open Sessions';
    }
    if (type.startsWith('nutra.meal') ||
        actionUrl.contains('meal') ||
        title.contains('meal')) {
      return 'Open Meal Plans';
    }
    if (type.startsWith('nutra.water') ||
        actionUrl.contains('water') ||
        actionUrl.contains('activity')) {
      return 'View Activity';
    }
    if (actionUrl.contains('workout') || title.contains('workout')) {
      return 'View Workouts';
    }
    if (type == 'followup_reminder' ||
        actionUrl.contains('enquir') ||
        actionUrl.contains('inquiry') ||
        actionUrl.contains('followup')) {
      return 'Open Enquiries';
    }
    if (actionUrl.contains('renewal') ||
        actionUrl.contains('membership') ||
        title.contains('renewal')) {
      return 'Open Membership';
    }
    return 'View Details';
  }

  /// Resolves the target Flutter screen for `notification`, or `null` when
  /// handled externally (call link) or best shown in the detail modal.
  static Widget? resolveDestinationScreen(
    Map<String, dynamic> notification, {
    required String role,
  }) {
    final r = role.toLowerCase();
    final isAdmin = r.contains('admin');
    final isTrainer = !isAdmin && r.contains('trainer');
    final isReceptionist = !isAdmin && !isTrainer && r.contains('receptionist');

    final type = (notification['type'] ?? '').toString().toLowerCase().trim();
    final title = (notification['title'] ?? '').toString().toLowerCase().trim();
    final message = (notification['message'] ?? '')
        .toString()
        .toLowerCase()
        .trim();
    final actionUrl = (notification['actionUrl'] ?? '')
        .toString()
        .toLowerCase()
        .trim();

    final isAppointment =
        actionUrl.contains('appointment') ||
        title.contains('appointment') ||
        (type == 'calendar' && message.contains('appointment'));

    if (isAppointment) {
      if (isAdmin) {
        return AdminAppointmentsScreen(
          initialTab: resolveAppointmentTab(notification, isProviderRole: true),
        );
      }
      if (isTrainer) {
        return TrainerAppointmentsScreen(
          initialTab: resolveAppointmentTab(notification, isProviderRole: true),
        );
      }
      if (isReceptionist) {
        return const ReceptionistEnquiriesScreen();
      }
      return AppointmentsListScreen(
        initialTab: resolveAppointmentTab(notification, isProviderRole: false),
      );
    }

    if (actionUrl.contains('/sessions') ||
        actionUrl.contains('/calendar') ||
        title.contains('session') ||
        type == 'calendar') {
      if (isAdmin) return const AdminSessionsScreen();
      if (isTrainer) return const TrainerSessionsScreen();
      if (isReceptionist) return const ReceptionistEnquiriesScreen();
      return const SessionsScreen();
    }

    if (type.startsWith('nutra.meal') ||
        actionUrl.contains('meal') ||
        title.contains('meal')) {
      if (isAdmin) return const AdminMealPlansScreen();
      if (isTrainer) return const TrainerMealTabsScreen();
      if (actionUrl.contains('my-meal-plans') || title.contains('assigned')) {
        return const MyMealPlansScreen();
      }
      return const NutritionScreen();
    }

    if (type.startsWith('nutra.water') ||
        actionUrl.contains('water') ||
        actionUrl.contains('activity')) {
      if (isAdmin) {
        return actionUrl.contains('monitoring')
            ? const AdminMonitoringScreen()
            : const AdminActivityLogScreen();
      }
      if (isTrainer) {
        return actionUrl.contains('water')
            ? const TrainerMonitoringScreen()
            : const TrainerActivityLogScreen();
      }
      return const WaterTrackerScreen();
    }

    if (actionUrl.contains('workout') || title.contains('workout')) {
      if (isAdmin) return const AdminWorkoutPlanScreen();
      if (isTrainer) return const TrainerWorkoutTabsScreen();
      return const WorkoutPlanScreen();
    }

    if (actionUrl.contains('monitoring')) {
      if (isAdmin) return const AdminMonitoringScreen();
      if (isTrainer) return const TrainerMonitoringScreen();
    }

    if (type == 'followup_reminder' ||
        actionUrl.contains('followup') ||
        actionUrl.contains('inquiry') ||
        actionUrl.contains('enquir') ||
        title.contains('enquiry') ||
        title.contains('follow-up') ||
        title.contains('followup')) {
      if (isAdmin) return const AdminEnquiriesScreen();
      if (isReceptionist) return const ReceptionistFollowUpsScreen();
    }

    if (actionUrl.contains('renewal') ||
        actionUrl.contains('membership') ||
        title.contains('renewal') ||
        title.contains('membership')) {
      if (isAdmin) return const AdminRenewalRequestsScreen();
      if (isTrainer) return const TrainerRenewalRequestsScreen();
      if (!isReceptionist) return const MembershipScreen();
    }

    if (actionUrl.contains('class') || title.contains('class')) {
      if (isAdmin) return const AdminClassesScreen();
      if (isTrainer) return const TrainerClassAttendanceScreen();
      if (!isReceptionist) return const ClassesScreen();
    }

    if (actionUrl.contains('payment') || title.contains('payment')) {
      if (isAdmin) return const AdminPaymentsScreen();
      if (!isTrainer && !isReceptionist) return const MembershipScreen();
    }

    if (actionUrl.contains('product') || actionUrl.contains('store')) {
      if (isAdmin) return const AdminProductsScreen();
      if (!isTrainer && !isReceptionist) return const StoreScreen();
    }

    if (actionUrl.contains('feedback') || title.contains('feedback')) {
      if (isAdmin) return const AdminFeedbackScreen();
      if (!isTrainer && !isReceptionist) return const FeedbackScreen();
    }

    if (actionUrl.contains('health') || actionUrl.contains('blood')) {
      if (!isAdmin && !isTrainer && !isReceptionist) {
        return const HealthScreen();
      }
    }

    if (actionUrl.contains('transformation')) {
      if (isTrainer) return const TrainerTransformationsScreen();
      if (!isAdmin && !isReceptionist) return const TransformationsScreen();
    }

    return null;
  }

  /// Marks any notification tap action and opens the corresponding call,
  /// destination screen, or detailed modal sheet.
  static Future<void> openNotification(
    BuildContext context,
    Map<String, dynamic> notification, {
    String? roleOverride,
    NotificationUrlLauncher? onLaunchUrl,
  }) async {
    final callUrl = extractVideoCallUrl(notification);
    final role = resolveRole(context, roleOverride: roleOverride);

    if (callUrl != null) {
      final launched = await _tryLaunchUrl(
        context,
        callUrl,
        title: (notification['title'] ?? 'Video Call').toString(),
        onLaunchUrl: onLaunchUrl,
      );
      if (launched || !context.mounted) {
        return;
      }
    }

    final targetScreen = resolveDestinationScreen(notification, role: role);
    if (targetScreen != null) {
      if (!context.mounted) return;
      await Navigator.of(
        context,
      ).push<void>(MaterialPageRoute(builder: (_) => targetScreen));
      return;
    }

    if (!context.mounted) return;
    await showNotificationDetailSheet(
      context,
      notification,
      onLaunchUrl: onLaunchUrl,
    );
  }

  static Future<bool> _tryLaunchUrl(
    BuildContext context,
    String rawUrl, {
    String title = 'Video Call',
    NotificationUrlLauncher? onLaunchUrl,
  }) async {
    if (onLaunchUrl != null) {
      await onLaunchUrl(rawUrl);
      return true;
    }
    if (!context.mounted) return false;
    return launchVideoCallUrl(context, url: rawUrl, title: title);
  }

  /// Displays the full notification details modal when a notification does not
  /// map to a dedicated screen or carries a generic external link.
  static Future<void> showNotificationDetailSheet(
    BuildContext context,
    Map<String, dynamic> notification, {
    NotificationUrlLauncher? onLaunchUrl,
  }) {
    final title = (notification['title'] ?? 'Notification').toString();
    final message = (notification['message'] ?? '').toString();
    final actionUrl = (notification['actionUrl'] ?? '').toString().trim();
    final actionText = (notification['actionText'] ?? 'Open Link')
        .toString()
        .trim();
    final externalUrl =
        extractVideoCallUrl(notification) ??
        ((actionUrl.startsWith('http://') || actionUrl.startsWith('https://'))
            ? actionUrl
            : null);

    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: _warmWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _sageBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: _paleSage,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.notifications_active_outlined,
                      color: _forestGreen,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: _darkText,
                      ),
                    ),
                  ),
                ],
              ),
              if (message.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  message,
                  style: const TextStyle(
                    fontSize: 14,
                    color: _mutedText,
                    height: 1.45,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  if (externalUrl != null) ...[
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () async {
                          Navigator.of(ctx).pop();
                          await _tryLaunchUrl(
                            context,
                            externalUrl,
                            title: title,
                            onLaunchUrl: onLaunchUrl,
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _forestGreen,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.open_in_new_rounded, size: 17),
                        label: Text(
                          actionText.isEmpty ? 'Open' : actionText,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _forestGreen,
                        side: const BorderSide(color: _sageBorder),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Close',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
