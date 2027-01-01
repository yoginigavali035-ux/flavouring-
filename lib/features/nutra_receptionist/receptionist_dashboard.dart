import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:dio/dio.dart';
import '../../core/constants/api_constants.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/services/api_service.dart';
import '../nutra_member/notifications/notifications_screen.dart';
import '../nutra_member/notifications/dashboard_notification_popup.dart';
import 'receptionist_navigation.dart';
import 'receptionist_members_screen.dart';
import 'receptionist_enquiries_screen.dart';
import 'receptionist_renewal_requests_screen.dart';
import 'package:nutraite/core/extensions/string_extension.dart';

class ReceptionistDashboardScreen extends StatefulWidget {
  final Function(int)? onNavigate;
  const ReceptionistDashboardScreen({Key? key, this.onNavigate}) : super(key: key);

  @override
  State<ReceptionistDashboardScreen> createState() => _ReceptionistDashboardScreenState();
}

class _ReceptionistDashboardScreenState extends State<ReceptionistDashboardScreen> {
  bool _isLoading = true;
  bool _isAttendanceLoading = false;
  Map<String, dynamic>? _attendanceStatus;
  int _totalMembers = 0;
  int _activeMembers = 0;
  int _todayEnquiries = 0;
  int _unreadNotifications = 0;

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  Future<void> _fetchData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        ApiService.get(ApiConstants.nutraAdminMembers),
        ApiService.get('${ApiConstants.gymInquiries}?limit=200'),
        ApiService.get(ApiConstants.nutraStaffAttendanceStatus),
        ApiService.get(ApiConstants.notificationsUnreadCount).catchError((_) => null),
      ]);

      if (!mounted) return;
      setState(() {
        final membersRes = results[0];
        if (membersRes.data['success'] == true) {
          final members = membersRes.data['data'] as List? ?? [];
          _totalMembers = members.length;
          _activeMembers = members.where((m) => m['status'] == 'Active').length;
        }

        final enquiriesRes = results[1];
        if (enquiriesRes.data['success'] == true) {
          final enquiries = enquiriesRes.data['data'] as List? ?? [];
          final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
          _todayEnquiries = enquiries.where((e) {
            return (e['createdAt']?.toString() ?? '').startsWith(today);
          }).length;
        }

        final attRes = results[2];
        final attData = attRes.data['data'] ?? attRes.data['attendance'] ?? attRes.data['attendanceStatus'];
        if (attData != null) {
          _attendanceStatus = Map<String, dynamic>.from(attData);
        }

        final notifRes = results[3];
        if (notifRes?.data?['success'] == true) {
          _unreadNotifications = (notifRes!.data['data']?['count'] as num?)?.toInt() ?? 0;
        }

        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _refreshAttendance() async {
    try {
      final res = await ApiService.get(ApiConstants.nutraStaffAttendanceStatus);
      if (!mounted) return;
      final att = res.data['data'] ?? res.data['attendance'] ?? res.data['attendanceStatus'];
      if (att != null) setState(() => _attendanceStatus = Map<String, dynamic>.from(att));
    } catch (_) {}
  }

  void _go(int index) {
    if (widget.onNavigate != null) {
      widget.onNavigate!(index);
    } else {
      final screens = {
        0: const ReceptionistMembersScreen(),
        1: const ReceptionistRenewalRequestsScreen(),
        3: const ReceptionistEnquiriesScreen(),
      };
      final s = screens[index];
      if (s != null && mounted) Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => s));
    }
  }

  String _getOrgId() {
    final user = Provider.of<AuthProvider>(context, listen: false).nutraUser;
    return user?['organizationAssigned']?.toString() ??
        user?['organizationId']?.toString() ??
        user?['organization']?['_id']?.toString() ??
        user?['orgId']?.toString() ??
        '';
  }

  Future<void> _handleCheckIn() async {
    final orgId = _getOrgId();
    setState(() => _isAttendanceLoading = true);
    try {
      final res = await ApiService.post(
        ApiConstants.nutraStaffCheckIn(orgId),
        data: orgId.isNotEmpty ? {'orgId': orgId} : null,
      );
      final d = res.data;
      if (d['status'] == true || d['success'] == true) {
        final att = d['data'] ?? d['attendance'];
        if (att != null) {
          setState(() => _attendanceStatus = Map<String, dynamic>.from(att));
        } else {
          await _refreshAttendance();
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Checked in successfully!'), backgroundColor: Color(BrandHex.staff)),
          );
        }
      } else {
        throw Exception(d['message'] ?? d['error'] ?? 'Check-in failed');
      }
    } catch (e) {
      String msg = 'Check-in failed';
      if (e is DioException) {
        msg = e.response?.data?['message'] ?? e.response?.data?['error'] ?? msg;
      } else {
        final s = e.toString();
        if (s.contains('Exception: ')) msg = s.replaceFirst('Exception: ', '');
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _isAttendanceLoading = false);
    }
  }

  Future<void> _handleCheckOut() async {
    setState(() => _isAttendanceLoading = true);
    try {
      final res = await ApiService.post(ApiConstants.nutraStaffCheckOut);
      final d = res.data;
      if (d['status'] == true || d['success'] == true) {
        final att = d['data'] ?? d['attendance'];
        if (att != null) {
          setState(() => _attendanceStatus = Map<String, dynamic>.from(att));
        } else {
          await _refreshAttendance();
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Checked out successfully!'), backgroundColor: Color(BrandHex.staff)),
          );
        }
      } else {
        throw Exception(d['message'] ?? d['error'] ?? 'Check-out failed');
      }
    } catch (e) {
      String msg = 'Check-out failed';
      if (e is DioException) {
        msg = e.response?.data?['message'] ?? e.response?.data?['error'] ?? msg;
      } else {
        final s = e.toString();
        if (s.contains('Exception: ')) msg = s.replaceFirst('Exception: ', '');
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _isAttendanceLoading = false);
    }
  }

  String _formatTime(String? iso) {
    if (iso == null) return '';
    try {
      return DateFormat('hh:mm a').format(DateTime.parse(iso).toLocal());
    } catch (_) {
      return iso;
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final user = Provider.of<AuthProvider>(context).nutraUser;
    final name = user?['name'] ?? user?['fullName'] ?? 'Receptionist';

    final clockIn = _attendanceStatus?['clockIn'];
    final clockOut = _attendanceStatus?['clockOut'];

    return DashboardNotificationHost(
      roleOverride: 'receptionist',
      onUnreadCountChanged: (count) {
        if (mounted && _unreadNotifications != count) {
          setState(() => _unreadNotifications = count);
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFf8fafc),
        drawer: NutraReceptionistDrawer(currentRoute: 'Dashboard', onNavigate: widget.onNavigate),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: Color(BrandHex.staff)),
        title: const Row(
          children: [
            Icon(Icons.spa, color: Color(BrandHex.staff), size: 22),
            SizedBox(width: 8),
            Text('Reception', style: TextStyle(color: Color(0xFF0f172a), fontWeight: FontWeight.bold, fontSize: 16)),
          ],
        ),
        actions: [
          Stack(clipBehavior: Clip.none, children: [
            IconButton(
              icon: const Icon(Icons.notifications_none_rounded, color: Color(BrandHex.staff)),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => NotificationsScreen(
                  drawer: NutraReceptionistDrawer(currentRoute: 'Notifications', onNavigate: widget.onNavigate),
                  headerColors: const [Color(0xFF0a7060), Color(BrandHex.staff)],
                )),
              ).then((_) => _fetchData()),
            ),
            if (_unreadNotifications > 0)
              Positioned(
                right: 6, top: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  constraints: const BoxConstraints(minWidth: 16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFe11d48),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                  child: Text(
                    _unreadNotifications > 99 ? '99+' : '$_unreadNotifications',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
          ]),
          IconButton(icon: const Icon(Icons.refresh, color: Color(BrandHex.staff)), onPressed: _fetchData),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _fetchData,
        color: const Color(BrandHex.staff),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Welcome + Attendance card
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(BrandHex.staff), Color(BrandHex.staffDeep)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Welcome back,', style: TextStyle(color: Colors.white.withOpacity(0.8), fontSize: 12)),
                          const SizedBox(height: 2),
                          Text(
                            name,
                            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            DateFormat('EEEE, dd MMM yyyy').format(DateTime.now()),
                            style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    _buildAttendanceBtn(clockIn, clockOut),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Stats row
              Row(
                children: [
                  Expanded(child: _buildStatCard('Total Members', _totalMembers.toString(), Icons.group_rounded, const Color(0xFF6366f1))),
                  const SizedBox(width: 10),
                  Expanded(child: _buildStatCard('Active', _activeMembers.toString(), Icons.verified_user_rounded, const Color(BrandHex.staff))),
                  const SizedBox(width: 10),
                  Expanded(child: _buildStatCard("Today's Leads", _todayEnquiries.toString(), Icons.query_stats_rounded, const Color(0xFFf59e0b))),
                ],
              ),
              const SizedBox(height: 20),

              const Text('Quick Actions', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF64748b), letterSpacing: 0.5)),
              const SizedBox(height: 10),

              _buildActionCard(Icons.group_outlined, 'Members', 'View & manage member directory', const Color(0xFF6366f1),
                  () => _go(0)),
              const SizedBox(height: 10),
              _buildActionCard(Icons.question_answer_outlined, 'Enquiries', 'Manage leads & follow-ups', const Color(BrandHex.staff),
                  () => _go(3)),
              const SizedBox(height: 10),
              _buildActionCard(Icons.autorenew_outlined, 'Renewal Requests', 'Approve & process renewals', const Color(0xFFf59e0b),
                  () => _go(1)),
              const SizedBox(height: 16),

              // Onboard card
              InkWell(
                onTap: () => _go(0),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: const Color(BrandHex.staffTint),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(BrandHex.staff), width: 1.5),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: const Color(BrandHex.staff), borderRadius: BorderRadius.circular(10)),
                        child: const Icon(Icons.person_add_rounded, color: Colors.white, size: 22),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Onboard New Member'.t, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0f172a))),
                            SizedBox(height: 2),
                            Text('Register & create membership instantly', style: TextStyle(fontSize: 12, color: Color(0xFF64748b))),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right, color: Color(BrandHex.staff), size: 22),
                    ],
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

  Widget _buildAttendanceBtn(String? clockIn, String? clockOut) {
    if (_isAttendanceLoading || (_isLoading && _attendanceStatus == null)) {
      return const SizedBox(width: 36, height: 36, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5));
    }
    if (clockIn == null) {
      return ElevatedButton.icon(
        onPressed: _handleCheckIn,
        icon: const Icon(Icons.login_rounded, size: 16),
        label: const Text('Check In', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: const Color(BrandHex.staff),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          elevation: 0,
        ),
      );
    } else if (clockOut == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('IN: ${_formatTime(clockIn)}', style: TextStyle(color: Colors.white.withOpacity(0.85), fontSize: 10, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            onPressed: _handleCheckOut,
            icon: const Icon(Icons.logout_rounded, size: 14),
            label: const Text('Check Out', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: const BorderSide(color: Colors.white, width: 1.5),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ),
        ],
      );
    } else {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('IN: ${_formatTime(clockIn)}', style: TextStyle(color: Colors.white.withOpacity(0.8), fontSize: 9)),
          Text('OUT: ${_formatTime(clockOut)}', style: TextStyle(color: Colors.white.withOpacity(0.8), fontSize: 9)),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: Colors.white.withOpacity(0.2), borderRadius: BorderRadius.circular(8)),
            child: const Text('DONE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 1)),
          ),
        ],
      );
    }
  }

  Widget _buildStatCard(String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFe2e8f0)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(color: color.withOpacity(0.1), shape: BoxShape.circle),
            child: Icon(icon, color: color, size: 16),
          ),
          const SizedBox(height: 8),
          if (_isLoading)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(color: color, strokeWidth: 2.2),
              ),
            )
          else
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Color(0xFF0f172a))),
            ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: Color(0xFF94a3b8)),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildActionCard(IconData icon, String title, String subtitle, Color color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFe2e8f0)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF0f172a))),
                  const SizedBox(height: 2),
                  Text(subtitle, style: const TextStyle(fontSize: 12, color: Color(0xFF64748b)), overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: color.withOpacity(0.7), size: 20),
          ],
        ),
      ),
    );
  }
}
