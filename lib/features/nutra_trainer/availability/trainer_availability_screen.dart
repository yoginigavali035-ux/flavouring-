import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:nutraite/core/services/api_service.dart';
import 'package:nutraite/core/constants/api_constants.dart';
import 'package:nutraite/features/nutra_trainer/trainer_navigation.dart';
import 'package:nutraite/core/extensions/string_extension.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import 'package:provider/provider.dart';

class TrainerAvailabilityScreen extends StatefulWidget {
  const TrainerAvailabilityScreen({super.key});

  @override
  State<TrainerAvailabilityScreen> createState() => _TrainerAvailabilityScreenState();
}

class _TrainerAvailabilityScreenState extends State<TrainerAvailabilityScreen> {
  static const Color _teal = Color(BrandHex.staff);
  static const Color _tealLight = Color(BrandHex.staffTint);
  static const Color _slateDark = Color(0xFF0f172a);
  static const Color _slateGrey = Color(0xFF64748b);
  static const Color _borderCol = Color(0xFFe2e8f0);

  static const List<String> _days = [
    'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday',
  ];

  bool _isLoading = true;
  bool _isSaving = false;
  bool _isPreviewLoading = false;

  String? _trainerId;
  List<Map<String, String>> _availability = [];

  // New block form state
  String _newDay = 'Monday';
  TimeOfDay _newStartTime = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay _newEndTime = const TimeOfDay(hour: 17, minute: 0);

  // Preview state
  DateTime _previewDate = DateTime.now();
  List<dynamic> _previewSlots = [];

  @override
  void initState() {
    super.initState();
    _fetchAvailability();
  }

  // ──────────────────────────── API CALLS ────────────────────────────

  Future<void> _fetchAvailability() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService.get(ApiConstants.nutraTrainerAvailability);
      if (res.data['success'] == true) {
        _trainerId = res.data['data']?['trainerId']?.toString();
        final raw = res.data['data']?['availability'];
        if (raw is List) {
          _availability = raw.map<Map<String, String>>((a) => {
            'dayOfWeek': a['dayOfWeek']?.toString() ?? 'Monday',
            'startTime': a['startTime']?.toString() ?? '09:00',
            'endTime': a['endTime']?.toString() ?? '17:00',
          }).toList();
        }
      }
    } catch (e) {
      _snack('Failed to load availability', isError: true);
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
        _fetchPreview();
      }
    }
  }

  Future<void> _saveAvailability() async {
    setState(() => _isSaving = true);
    try {
      final res = await ApiService.put(
        ApiConstants.nutraTrainerAvailability,
        data: {'availability': _availability},
      );
      if (res.data['success'] == true) {
        _snack('Availability saved successfully');
        await _fetchAvailability();
      } else {
        _snack(res.data['message'] ?? 'Failed to save', isError: true);
      }
    } catch (e) {
      _snack('Failed to save availability', isError: true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _fetchPreview() async {
    if (_trainerId == null || _trainerId!.isEmpty) return;
    if (!mounted) return;
    setState(() => _isPreviewLoading = true);
    try {
      final dateStr = DateFormat('yyyy-MM-dd').format(_previewDate);
      final res = await ApiService.get(
        ApiConstants.nutraAvailabilitySlots(_trainerId!, false),
        queryParams: {'date': dateStr, 'slotDuration': 30},
      );
      if (mounted) {
        if (res.data['success'] == true) {
          setState(() {
            _previewSlots = List<dynamic>.from(res.data['data']?['slots'] ?? []);
          });
        } else {
          setState(() => _previewSlots = []);
        }
      }
    } catch (e) {
      if (mounted) setState(() => _previewSlots = []);
    } finally {
      if (mounted) setState(() => _isPreviewLoading = false);
    }
  }

  // ──────────────────────────── HELPERS ────────────────────────────

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.white, fontSize: 13)),
      backgroundColor: isError ? const Color(0xFFd62828) : _teal,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      duration: const Duration(seconds: 2),
    ));
  }

  String _formatTod(TimeOfDay tod) =>
      '${tod.hour.toString().padLeft(2, '0')}:${tod.minute.toString().padLeft(2, '0')}';

  Map<String, List<Map<String, String>>> get _grouped {
    final map = <String, List<Map<String, String>>>{};
    for (final d in _days) {
      map[d] = [];
    }
    for (final a in _availability) {
      final day = a['dayOfWeek'] ?? 'Monday';
      if (map.containsKey(day)) {
        map[day]!.add(a);
      }
    }
    for (final d in _days) {
      map[d]!.sort((x, y) => (x['startTime'] ?? '').compareTo(y['startTime'] ?? ''));
    }
    return map;
  }

  void _addBlock() {
    final startStr = _formatTod(_newStartTime);
    final endStr = _formatTod(_newEndTime);

    if (endStr.compareTo(startStr) <= 0) {
      _snack('End time must be after start time', isError: true);
      return;
    }

    setState(() {
      _availability.add({
        'dayOfWeek': _newDay,
        'startTime': startStr,
        'endTime': endStr,
      });
    });
  }

  void _removeBlock(String dayOfWeek, int indexInDay) {
    setState(() {
      int cursor = 0;
      _availability.removeWhere((a) {
        if (a['dayOfWeek'] == dayOfWeek) {
          if (cursor == indexInDay) {
            cursor++;
            return true;
          }
          cursor++;
        }
        return false;
      });
    });
  }

  Future<void> _pickTime({required bool isStart}) async {
    final initial = isStart ? _newStartTime : _newEndTime;
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.light(primary: _teal, onPrimary: Colors.white, onSurface: _slateDark),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() {
        if (isStart) {
          _newStartTime = picked;
        } else {
          _newEndTime = picked;
        }
      });
    }
  }

  Future<void> _pickPreviewDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _previewDate,
      firstDate: DateTime.now().subtract(const Duration(days: 30)),
      lastDate: DateTime.now().add(const Duration(days: 90)),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.light(primary: _teal, onPrimary: Colors.white, onSurface: _slateDark),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() => _previewDate = picked);
      _fetchPreview();
    }
  }

  // ──────────────────────────── BUILD ────────────────────────────

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    return Scaffold(
      backgroundColor: const Color(0xFFf8fafc),
      drawer: const NutraTrainerDrawer(currentRoute: 'Availability'),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: _slateDark),
        title: const Text('Availability', style: TextStyle(color: _slateDark, fontWeight: FontWeight.bold, fontSize: 18)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton.icon(
              onPressed: (_isSaving || _isLoading) ? null : _saveAvailability,
              icon: _isSaving
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.check_rounded, size: 16),
              label: Text(_isSaving ? 'Saving…' : 'Save', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              style: TextButton.styleFrom(
                backgroundColor: _teal,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _teal))
          : RefreshIndicator(
              onRefresh: _fetchAvailability,
              color: _teal,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ── Header banner ──
                    _buildHeaderBanner(),
                    const SizedBox(height: 20),

                    // ── Add block form ──
                    _buildAddBlockCard(),
                    const SizedBox(height: 20),

                    // ── Weekly schedule ──
                    _buildWeeklySchedule(),
                    const SizedBox(height: 24),

                    // ── Slot preview ──
                    _buildSlotPreview(),
                  ],
                ),
              ),
            ),
    );
  }

  // ── Header Banner ──
  Widget _buildHeaderBanner() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(BrandHex.staff), Color(0xFF0f172a)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(color: _teal.withValues(alpha: 0.25), blurRadius: 16, offset: const Offset(0, 6)),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
            ),
            child: const Icon(Icons.access_time_filled_rounded, color: Colors.white, size: 28),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Weekly Availability',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: -0.3),
                ),
                SizedBox(height: 4),
                Text('Define your open hours. Members can only book inside these windows.'.t,
                  style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.7), height: 1.4),
                ),
                if (_trainerId != null) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Trainer ID: $_trainerId',
                      style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.white.withValues(alpha: 0.8)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Add Block Card ──
  Widget _buildAddBlockCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _borderCol),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 8, offset: const Offset(0, 3))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'ADD NEW BLOCK',
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: _slateGrey, letterSpacing: 0.8),
          ),
          const SizedBox(height: 12),

          // Day selector
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: const Color(0xFFf8fafc),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _borderCol),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _newDay,
                isExpanded: true,
                icon: const Icon(Icons.arrow_drop_down_rounded, color: _teal),
                style: const TextStyle(color: _slateDark, fontSize: 13, fontWeight: FontWeight.bold),
                onChanged: (val) => setState(() => _newDay = val ?? 'Monday'),
                items: _days.map((d) => DropdownMenuItem(value: d, child: Text(d))).toList(),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Time pickers row
          Row(
            children: [
              Expanded(child: _timePickerTile('START', _newStartTime, () => _pickTime(isStart: true))),
              const SizedBox(width: 12),
              Expanded(child: _timePickerTile('END', _newEndTime, () => _pickTime(isStart: false))),
            ],
          ),
          const SizedBox(height: 14),

          // Add button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _addBlock,
              style: ElevatedButton.styleFrom(
                backgroundColor: _slateDark,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                elevation: 0,
              ),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add Block', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _timePickerTile(String label, TimeOfDay value, VoidCallback onTap) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: _slateGrey, letterSpacing: 0.8)),
        const SizedBox(height: 6),
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFf8fafc),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _borderCol),
            ),
            child: Row(
              children: [
                const Icon(Icons.schedule_rounded, color: _teal, size: 16),
                const SizedBox(width: 8),
                Text(
                  _formatTod(value),
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: _slateDark),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ── Weekly Schedule Accordion ──
  Widget _buildWeeklySchedule() {
    final grouped = _grouped;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _borderCol),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 8, offset: const Offset(0, 3))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'WEEKLY SCHEDULE',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: _slateGrey, letterSpacing: 0.8),
              ),
              Text(
                '${_availability.length} block${_availability.length == 1 ? '' : 's'}',
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: _slateGrey),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...List.generate(_days.length, (i) {
            final day = _days[i];
            final blocks = grouped[day] ?? [];
            return _buildDayRow(day, blocks, i == _days.length - 1);
          }),
        ],
      ),
    );
  }

  Widget _buildDayRow(String day, List<Map<String, String>> blocks, bool isLast) {
    final hasBlocks = blocks.isNotEmpty;

    return Container(
      margin: EdgeInsets.only(bottom: isLast ? 0 : 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: hasBlocks ? _tealLight : const Color(0xFFf8fafc),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: hasBlocks ? _teal.withValues(alpha: 0.15) : _borderCol,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: hasBlocks ? _teal : const Color(0xFFcbd5e1),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    day,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: hasBlocks ? _slateDark : _slateGrey,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: hasBlocks ? _teal.withValues(alpha: 0.1) : const Color(0xFFf1f5f9),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${blocks.length} block${blocks.length == 1 ? '' : 's'}',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: hasBlocks ? _teal : _slateGrey,
                  ),
                ),
              ),
            ],
          ),
          if (!hasBlocks)
            const Padding(
              padding: EdgeInsets.only(top: 6, left: 16),
              child: Text('No availability', style: TextStyle(fontSize: 12, color: Color(0xFFa3b3c7))),
            ),
          if (hasBlocks) ...[
            const SizedBox(height: 8),
            ...List.generate(blocks.length, (idx) {
              final b = blocks[idx];
              return Container(
                margin: EdgeInsets.only(bottom: idx == blocks.length - 1 ? 0 : 6),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _teal.withValues(alpha: 0.1)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.schedule_rounded, size: 14, color: _teal),
                        const SizedBox(width: 8),
                        Text(
                          '${b['startTime']} – ${b['endTime']}',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: _slateDark),
                        ),
                      ],
                    ),
                    InkWell(
                      onTap: () => _removeBlock(day, idx),
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFfef2f2),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: const Color(0xFFfecaca)),
                        ),
                        child: const Text(
                          'Remove',
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFFd62828)),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  // ── Slot Preview ──
  Widget _buildSlotPreview() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _borderCol),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 8, offset: const Offset(0, 3))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'SLOT PREVIEW',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: _slateGrey, letterSpacing: 0.8),
              ),
              Row(
                children: [
                  InkWell(
                    onTap: _pickPreviewDate,
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      decoration: BoxDecoration(
                        color: const Color(0xFFf8fafc),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: _borderCol),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.calendar_month_rounded, size: 14, color: _teal),
                          const SizedBox(width: 6),
                          Text(
                            DateFormat('yyyy-MM-dd').format(_previewDate),
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: _slateDark),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: (_isPreviewLoading || _trainerId == null) ? null : _fetchPreview,
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      decoration: BoxDecoration(
                        color: _slateDark,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: _isPreviewLoading
                          ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.refresh_rounded, size: 16, color: Colors.white),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),

          if (_trainerId == null)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFfffbeb),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFfde68a)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: Color(0xFFf59e0b), size: 20),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Trainer profile not found. Ask admin to create your NutraTrainer profile.',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF92400e)),
                    ),
                  ),
                ],
              ),
            )
          else if (_isPreviewLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 30),
              child: Center(child: CircularProgressIndicator(color: _teal)),
            )
          else if (_previewSlots.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 30),
              alignment: Alignment.center,
              child: Column(
                children: [
                  Icon(Icons.event_busy_rounded, size: 40, color: _slateGrey.withValues(alpha: 0.5)),
                  const SizedBox(height: 8),
                  const Text(
                    'No slots available for this date.',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _slateGrey),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Add availability blocks above and save.',
                    style: TextStyle(fontSize: 11, color: Color(0xFFa3b3c7)),
                  ),
                ],
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _previewSlots.map<Widget>((s) {
                final label = s['label']?.toString() ?? '';
                final status = s['status']?.toString() ?? '';
                final isBooked = status.toUpperCase() == 'BOOKED';

                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: isBooked ? const Color(0xFFf8fafc) : _tealLight,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isBooked ? _borderCol : _teal.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: isBooked ? _slateGrey : _slateDark,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: isBooked
                              ? const Color(0xFFe2e8f0)
                              : _teal.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          status.toUpperCase(),
                          style: TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.5,
                            color: isBooked ? _slateGrey : _teal,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }
}
