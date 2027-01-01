import 'package:flutter/foundation.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_service.dart';

/// Sends the in-app notification a member receives when a workout plan is
/// assigned to them.
///
/// The assign endpoint (`POST /api/gym/templates/:id/assign`) stores the
/// assignment but, unlike meal-plan assignment, creates no notification. The
/// app therefore posts one per member to the shared notifications endpoint
/// (`POST /api/notifications`), worded like the meal-plan one and linked to the
/// member workouts page, so it shows in the member's Notifications screen and
/// opens their Workout Plan when tapped.

/// Posts one notification body; replaceable in tests.
typedef WorkoutNotificationPoster = Future<void> Function(Map<String, dynamic> body);

Future<void> _post(Map<String, dynamic> body) async {
  await ApiService.post(ApiConstants.notifications, data: body);
}

/// Poster used by every workout assign flow.
WorkoutNotificationPoster workoutNotificationPoster = _post;

final RegExp _objectId = RegExp(r'^[a-fA-F0-9]{24}$');

/// The member's login user id (the notification recipient), or '' if absent.
///
/// Assignments use the member record id (`_id`); notifications are addressed
/// to the user account, which the admin and trainer member lists return as
/// `userId` (or a populated / raw `user`).
String workoutMemberUserId(Map member) {
  for (final candidate in [member['userId'], member['user']]) {
    final value = candidate is Map ? (candidate['_id'] ?? candidate['id']) : candidate;
    final id = value?.toString().trim() ?? '';
    if (_objectId.hasMatch(id)) return id;
  }
  return '';
}

/// Notification body for one member.
Map<String, dynamic> workoutAssignedNotification(String recipientUserId, String planName) {
  final name = planName.trim();
  return {
    'recipient': recipientUserId,
    'type': 'info',
    'title': 'New Workout Plan Assigned',
    'message': name.isEmpty
        ? 'A new workout plan has been assigned to you.'
        : 'A new workout plan "$name" has been assigned to you.',
    'actionUrl': '/nutramember/workouts',
    'actionText': 'View Workouts',
    'priority': 'medium',
  };
}

/// Notifies each assigned member. Best effort: a failed notification never
/// fails the assignment that already succeeded. Returns how many were sent.
Future<int> notifyWorkoutPlanAssigned({
  required String planName,
  required Iterable<Map> members,
}) async {
  final recipients = <String>{};
  for (final m in members) {
    final id = workoutMemberUserId(m);
    if (id.isNotEmpty) recipients.add(id);
  }
  final results = await Future.wait(recipients.map((id) async {
    try {
      await workoutNotificationPoster(workoutAssignedNotification(id, planName));
      return true;
    } catch (e) {
      debugPrint('Workout assignment notification failed for $id: $e');
      return false;
    }
  }));
  return results.where((ok) => ok).length;
}

/// The member maps (from [members]) whose record id is in [memberIds].
List<Map> workoutMembersByIds(Iterable<dynamic> members, Iterable<String> memberIds) {
  final wanted = memberIds.map((e) => e.trim()).toSet();
  return members
      .whereType<Map>()
      .where((m) => wanted.contains((m['_id'] ?? m['id'])?.toString().trim() ?? ''))
      .toList();
}
