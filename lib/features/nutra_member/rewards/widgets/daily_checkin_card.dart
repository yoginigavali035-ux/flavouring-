import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';

import '../models/rewards_model.dart';

class DailyCheckInCard extends StatelessWidget {
  final DailyCheckInStatusModel status;
  final bool unsavedWorkoutSelected;
  final bool unsavedDietSelected;
  final bool isLoading;
  final bool isSubmitting;
  final VoidCallback onToggleWorkout;
  final VoidCallback onToggleDiet;
  final VoidCallback onSubmit;

  const DailyCheckInCard({
    super.key,
    required this.status,
    required this.unsavedWorkoutSelected,
    required this.unsavedDietSelected,
    required this.isLoading,
    required this.isSubmitting,
    required this.onToggleWorkout,
    required this.onToggleDiet,
    required this.onSubmit,
  });

  static const Color _forestGreen = Color(BrandHex.primary);
  static const Color _deepTeal = Color(0xFF0C7C68);
  static const Color _cardBg = Colors.white;
  static const Color _borderColor = Color(BrandHex.tint7);
  static const Color _sageTint = Color(BrandHex.tint5);
  static const Color _headingInk = Color(BrandHex.ink);
  static const Color _mutedInk = Color(0xFF5D6C63);
  static const Color _disabledBg = Color(0xFFDDE2DF);
  static const Color _disabledFg = Color(0xFF6B7971);

  bool get _workoutChecked => status.workoutCompleted || unsavedWorkoutSelected;
  bool get _dietChecked => status.dietCompleted || unsavedDietSelected;

  bool get _allLoggedToday =>
      status.alreadyLogged || (status.workoutCompleted && status.dietCompleted);

  bool get _hasEligibleSelection =>
      (!status.workoutCompleted && unsavedWorkoutSelected) ||
      (!status.dietCompleted && unsavedDietSelected);

  int get _selectedCount =>
      (_workoutChecked ? 1 : 0) + (_dietChecked ? 1 : 0);

  @override
  Widget build(BuildContext context) {
    final bool canSubmit =
        !isLoading && !isSubmitting && !_allLoggedToday && _hasEligibleSelection;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: const [
                  Icon(
                    Icons.event_available_rounded,
                    color: _forestGreen,
                    size: 20,
                  ),
                  SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Today’s mission',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: _headingInk,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: _sageTint,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  '$_selectedCount of 2 selected',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _forestGreen,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Select what you completed today.',
            style: TextStyle(
              fontSize: 13.5,
              color: _mutedInk,
            ),
          ),
          const SizedBox(height: 14),
          if (isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: CircularProgressIndicator(color: _forestGreen),
              ),
            )
          else ...[
            _MissionOptionRow(
              checkboxKey: const Key('mission_checkbox_workout'),
              title: 'Completed workout',
              icon: Icons.fitness_center_rounded,
              isSelected: _workoutChecked,
              isLockedSaved: status.workoutCompleted,
              enabled: !isSubmitting && !status.workoutCompleted,
              onTap: onToggleWorkout,
            ),
            const SizedBox(height: 10),
            _MissionOptionRow(
              checkboxKey: const Key('mission_checkbox_meal'),
              title: 'Followed meal plan',
              icon: Icons.restaurant_rounded,
              isSelected: _dietChecked,
              isLockedSaved: status.dietCompleted,
              enabled: !isSubmitting && !status.dietCompleted,
              onTap: onToggleDiet,
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: canSubmit ? onSubmit : null,
                style: ButtonStyle(
                  backgroundColor: WidgetStateProperty.resolveWith((states) {
                    if (states.contains(WidgetState.disabled)) {
                      return _disabledBg;
                    }
                    return _deepTeal;
                  }),
                  foregroundColor: WidgetStateProperty.resolveWith((states) {
                    if (states.contains(WidgetState.disabled)) {
                      return _disabledFg;
                    }
                    return Colors.white;
                  }),
                  elevation: const WidgetStatePropertyAll(0),
                  padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  ),
                  shape: WidgetStatePropertyAll(
                    RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                child: _buildButtonContent(),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildButtonContent() {
    if (isSubmitting) {
      return const Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white,
            ),
          ),
          SizedBox(width: 10),
          Flexible(
            child: Text(
              'Logging...',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      );
    }

    if (_allLoggedToday) {
      return const Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_circle_outline_rounded, size: 18),
          SizedBox(width: 8),
          Flexible(
            child: Text(
              'Logged today',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      );
    }

    return const Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.local_fire_department_outlined, size: 19),
        SizedBox(width: 8),
        Flexible(
          child: Text(
            'Log today’s wins',
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _MissionOptionRow extends StatelessWidget {
  final Key? checkboxKey;
  final String title;
  final IconData icon;
  final bool isSelected;
  final bool isLockedSaved;
  final bool enabled;
  final VoidCallback onTap;

  const _MissionOptionRow({
    this.checkboxKey,
    required this.title,
    required this.icon,
    required this.isSelected,
    required this.isLockedSaved,
    required this.enabled,
    required this.onTap,
  });

  static const Color _forestGreen = Color(BrandHex.primary);
  static const Color _sageTint = Color(BrandHex.tint5);
  static const Color _borderColor = Color(BrandHex.tint7);
  static const Color _headingInk = Color(BrandHex.ink);

  @override
  Widget build(BuildContext context) {
    final rowBg = isSelected ? _forestGreen : Colors.white;
    final rowBorder = isSelected ? _forestGreen : _borderColor;
    final titleColor = isSelected ? Colors.white : _headingInk;
    final iconTileBg = isSelected
        ? Colors.white.withValues(alpha: 0.16)
        : _sageTint;
    final iconColor = isSelected ? Colors.white : _forestGreen;

    return Semantics(
      button: true,
      checked: isSelected,
      enabled: enabled,
      label: title,
      child: Material(
        color: rowBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: rowBorder, width: 1.2),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: iconTileBg,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: iconColor, size: 19),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: titleColor,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                // Visual-only indicator inside the single full-row InkWell so
                // tapping the checkbox or row toggles the activity exactly once.
                KeyedSubtree(
                  key: checkboxKey,
                  child: isSelected
                      ? Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: isLockedSaved
                                ? Colors.white.withValues(alpha: 0.9)
                                : Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.check_rounded,
                            size: 16,
                            color: _forestGreen,
                          ),
                        )
                      : Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(
                              color: const Color(0xFF2D3E34),
                              width: 1.6,
                            ),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
