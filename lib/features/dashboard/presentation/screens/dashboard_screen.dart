import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/utils/bengali_digits.dart';
import '../../../../core/utils/responsive.dart';
import '../../../applications/data/services/land_portal_helper.dart';
import '../../../applications/presentation/providers/application_providers.dart';
import '../../../applications/presentation/screens/application_create_screen.dart';
import '../../../applications/presentation/screens/application_list_screen.dart';
import '../../../applications/presentation/screens/land_portal_webview_screen.dart';
import '../../../backup/presentation/screens/backup_restore_screen.dart';
import '../../../persons/presentation/screens/person_list_screen.dart';
import '../../../tasks/presentation/providers/task_providers.dart';
import '../../../tasks/presentation/screens/task_create_edit_screen.dart';
import '../../../tasks/presentation/screens/task_list_screen.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  final void Function(int tabIndex)? onNavigateTab;

  const DashboardScreen({super.key, this.onNavigateTab});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  bool _isNavigatingToTasks = false;

  void _openTasks() async {
    if (_isNavigatingToTasks) return;
    _isNavigatingToTasks = true;
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (ctx) => const TaskListScreen()),
    );
    _isNavigatingToTasks = false;
  }

  void _openFilteredApplications(String filterKey) {
    ref
        .read(applicationFilterProvider.notifier)
        .applyDashboardStatusFilter(filterKey);
    if (widget.onNavigateTab != null) {
      widget.onNavigateTab!(1);
    } else {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (ctx) => ApplicationListScreen(initialStatusFilter: filterKey),
        ),
      );
    }
  }

  String _getTodayFormatted() {
    final now = DateTime.now();
    const dayNames = {
      1: 'সোমবার',
      2: 'মঙ্গলবার',
      3: 'বুধবার',
      4: 'বৃহস্পতিবার',
      5: 'শুক্রবার',
      6: 'শনিবার',
      7: 'রবিবার',
    };
    final dayName = dayNames[now.weekday] ?? '';
    final dateStr =
        BengaliDigits.toBengali('${now.day}/${now.month}/${now.year}');
    return 'আজ: $dateStr, $dayName';
  }

  @override
  Widget build(BuildContext context) {
    final appsAsync = ref.watch(applicationsWithFinancialsStreamProvider);
    final todayTasksAsync = ref.watch(todayTasksCountProvider);
    final todayTasksCount = todayTasksAsync.valueOrNull ?? 0;

    final apps = appsAsync.valueOrNull ?? const [];
    final totalCount = apps.length;

    final statusCounts = <String, int>{};
    int ongoingCount = 0;
    for (final item in apps) {
      final status = item.application.status;
      statusCounts[status] = (statusCounts[status] ?? 0) + 1;
      if (status != 'সম্পন্ন' && status != 'নামঞ্জুর' && status != 'বাতিল') {
        ongoingCount++;
      }
    }

    final statusItems = <_DashboardStatusItem>[
      _DashboardStatusItem(
        label: 'চলমান',
        count: ongoingCount,
        color: AppColors.primary,
        icon: Icons.autorenew_rounded,
        filterKey: 'ongoing',
      ),
      _DashboardStatusItem(
        label: 'আবেদন',
        count: statusCounts['আবেদন'] ?? 0,
        color: AppColors.statusNew,
        icon: Icons.note_add_outlined,
        filterKey: 'আবেদন',
      ),
      _DashboardStatusItem(
        label: 'প্রস্তাব',
        count: statusCounts['প্রস্তাব প্রেরণ'] ?? 0,
        color: AppColors.statusSent,
        icon: Icons.send_outlined,
        filterKey: 'প্রস্তাব প্রেরণ',
      ),
      _DashboardStatusItem(
        label: 'শুনানি',
        count: statusCounts['শুনানি'] ?? 0,
        color: AppColors.statusHearing,
        icon: Icons.gavel_rounded,
        filterKey: 'hearing',
      ),
      _DashboardStatusItem(
        label: 'মঞ্জুর',
        count: statusCounts['মঞ্জুর'] ?? 0,
        color: AppColors.statusApproved,
        icon: Icons.verified_outlined,
        filterKey: 'মঞ্জুর',
      ),
      _DashboardStatusItem(
        label: 'সম্পন্ন',
        count: statusCounts['সম্পন্ন'] ?? 0,
        color: AppColors.statusCompleted,
        icon: Icons.task_alt_rounded,
        filterKey: 'completed',
      ),
      _DashboardStatusItem(
        label: 'নামঞ্জুর',
        count: statusCounts['নামঞ্জুর'] ?? 0,
        color: AppColors.statusRejected,
        icon: Icons.cancel_outlined,
        filterKey: 'নামঞ্জুর',
      ),
      _DashboardStatusItem(
        label: 'অপেক্ষমাণ',
        count: statusCounts['অপেক্ষমাণ'] ?? 0,
        color: AppColors.statusWaiting,
        icon: Icons.hourglass_empty_rounded,
        filterKey: 'অপেক্ষমাণ',
      ),
      _DashboardStatusItem(
        label: 'আজকের কাজ',
        count: todayTasksCount,
        color: AppColors.rose,
        icon: Icons.today_rounded,
        onTap: _openTasks,
      ),
    ];

    final isWide = context.isWide;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: isWide
            ? FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  children: [
                    Text(
                      'ড্যাশবোর্ড ওভারভিউ',
                      style: AppTypography.headingSmall.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 18,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.slate100,
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusSm),
                        border: Border.all(color: AppColors.border, width: 0.8),
                      ),
                      child: Text(
                        _getTodayFormatted(),
                        style: AppTypography.bodySmall.copyWith(
                          color: AppColors.textSecondary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            : Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    margin: const EdgeInsets.only(right: 10),
                    decoration: BoxDecoration(
                      borderRadius:
                          BorderRadius.circular(AppSpacing.radiusMd),
                      border: Border.all(color: AppColors.border, width: 1),
                      boxShadow: const [
                        BoxShadow(
                          color: Color.fromRGBO(15, 23, 42, 0.05),
                          blurRadius: 4,
                          offset: Offset(0, 1),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius:
                          BorderRadius.circular(AppSpacing.radiusMd),
                      child: Image.asset(
                        'assets/images/app_logo.jpeg',
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'রজব ভূমি সেবা ঘর',
                          style: AppTypography.headingSmall.copyWith(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w800,
                            fontSize: 17,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          _getTodayFormatted(),
                          style: AppTypography.bodySmall.copyWith(
                            color: AppColors.textSecondary,
                            fontSize: 11,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
        actions: [
          IconButton(
            icon: const Icon(
              Icons.language_rounded,
              color: AppColors.primary,
              size: 22,
            ),
            tooltip: 'ভূমি পোর্টাল (LSG)',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (ctx) => const LandPortalWebViewScreen(
                    initialUrl: LandPortalHelper.lsgLoginUrl,
                  ),
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.cloud_done_outlined,
                color: AppColors.emerald, size: 22),
            tooltip: 'ব্যাকআপ স্ট্যাটাস',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                    builder: (ctx) => const BackupRestoreScreen()),
              );
            },
          ),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: IconButton(
              tooltip:
                  'আজকের কাজ (${BengaliDigits.toBengali(todayTasksCount)})',
              onPressed: _openTasks,
              icon: Badge(
                isLabelVisible: todayTasksCount > 0,
                label: Text(
                  BengaliDigits.toBengali(todayTasksCount),
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                backgroundColor: AppColors.rose,
                child: const Icon(Icons.notifications_none_outlined, size: 22),
              ),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(applicationsWithFinancialsStreamProvider);
          ref.invalidate(todayTasksCountProvider);
        },
        child: ResponsiveContainer(
          maxWidth: ResponsiveBreakpoints.maxContentWidth,
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              isWide ? AppSpacing.xl : AppSpacing.base,
              isWide ? AppSpacing.base : AppSpacing.sm,
              isWide ? AppSpacing.xl : AppSpacing.base,
              AppSpacing.xl,
            ),
            children: [
              // Instant Search Box - Jump to file directly
              _buildInstantSearchBar(),

              const SizedBox(height: AppSpacing.base),

              // Operational Quick Actions Bar & Pipeline Status
              _buildQuickActions(),
              const SizedBox(height: AppSpacing.base),
              _buildApplicationStatusGrid(
                totalCount: totalCount,
                items: statusItems,
                isWide: isWide,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInstantSearchBar() {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          widget.onNavigateTab?.call(1);
        },
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            border: Border.all(color: AppColors.border),
            boxShadow: const [
              BoxShadow(
                color: Color.fromRGBO(15, 23, 42, 0.03),
                blurRadius: 6,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              const Icon(Icons.search, size: 20, color: AppColors.slate400),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'গ্রাহক নাম, মোবাইল বা কেস নম্বর দিয়ে ফাইল খুঁজুন...',
                  style:
                      AppTypography.bodyMedium.copyWith(color: AppColors.slate400),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primarySurface,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusXs),
                  border: Border.all(color: AppColors.primaryLight, width: 0.8),
                ),
                child: Text(
                  'খুঁজুন',
                  style: AppTypography.labelMedium.copyWith(
                    color: AppColors.primary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuickActions() {
    return Container(
      padding: const EdgeInsets.symmetric(
          vertical: AppSpacing.md, horizontal: AppSpacing.sm),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color.fromRGBO(15, 23, 42, 0.03),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 8, bottom: 8),
            child: Text(
              'কুইক অ্যাকশন',
              style: AppTypography.headingSmall
                  .copyWith(fontSize: 14.5, fontWeight: FontWeight.w700),
            ),
          ),
          Row(
            children: [
              _buildQuickActionBtn(
                icon: Icons.post_add,
                label: 'নতুন আবেদন',
                color: AppColors.primary,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                        builder: (ctx) => const ApplicationCreateScreen()),
                  );
                },
              ),
              const SizedBox(width: AppSpacing.sm),
              _buildQuickActionBtn(
                icon: Icons.add_task,
                label: 'নতুন কাজ',
                color: const Color(0xFF8B5CF6),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                        builder: (ctx) => const TaskCreateEditScreen()),
                  );
                },
              ),
              const SizedBox(width: AppSpacing.sm),
              _buildQuickActionBtn(
                icon: Icons.people_outline,
                label: 'গ্রাহক খাতা',
                color: AppColors.emerald,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (ctx) => const PersonListScreen()),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionBtn({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 23),
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: AppTypography.labelMedium.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                  maxLines: 1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildApplicationStatusGrid({
    required int totalCount,
    required List<_DashboardStatusItem> items,
    required bool isWide,
  }) {
    const columns = 3;
    final rows = <List<_DashboardStatusItem>>[];
    for (var i = 0; i < items.length; i += columns) {
      rows.add(items.sublist(
        i,
        i + columns > items.length ? items.length : i + columns,
      ));
    }

    return Container(
      padding: const EdgeInsets.all(AppSpacing.base),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color.fromRGBO(15, 23, 42, 0.03),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'ফাইলের বর্তমান অবস্থা',
                  style: AppTypography.headingSmall
                      .copyWith(fontSize: 14.5, fontWeight: FontWeight.w700),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              InkWell(
                onTap: () => _openFilteredApplications('all'),
                borderRadius: BorderRadius.circular(AppSpacing.radiusXs),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.primarySurface,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusXs),
                  ),
                  child: Text(
                    'মোট ${BengaliDigits.toBengali(totalCount)} টি ফাইল',
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.primary,
                      fontWeight: FontWeight.bold,
                      fontSize: 11.5,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          for (var rowIdx = 0; rowIdx < rows.length; rowIdx++) ...[
            if (rowIdx > 0)
              SizedBox(height: isWide ? AppSpacing.md : AppSpacing.sm + 2),
            Row(
              children: [
                for (var colIdx = 0; colIdx < rows[rowIdx].length; colIdx++) ...[
                  if (colIdx > 0)
                    SizedBox(width: isWide ? AppSpacing.md : AppSpacing.sm + 2),
                  _buildPipelineStatusItem(
                    item: rows[rowIdx][colIdx],
                    isWide: isWide,
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPipelineStatusItem({
    required _DashboardStatusItem item,
    required bool isWide,
  }) {
    final isEmpty = item.count == 0;
    final cardBg = isEmpty
        ? AppColors.slate50
        : item.color.withValues(alpha: 0.08);
    final cardBorder = isEmpty
        ? AppColors.border
        : item.color.withValues(alpha: 0.24);
    final countColor = isEmpty ? AppColors.slate400 : item.color;
    final labelColor = isEmpty ? AppColors.slate500 : AppColors.textSecondary;

    return Expanded(
      child: InkWell(
        onTap: item.onTap ??
            () {
              if (item.filterKey != null) {
                _openFilteredApplications(item.filterKey!);
              }
            },
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        child: Container(
          padding: EdgeInsets.symmetric(
            vertical: isWide ? 16 : 14,
            horizontal: isWide ? 12 : 8,
          ),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            border: Border.all(color: cardBorder),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: EdgeInsets.all(isWide ? 8 : 7),
                decoration: BoxDecoration(
                  color: isEmpty
                      ? AppColors.slate200.withValues(alpha: 0.65)
                      : item.color.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  item.icon,
                  size: isWide ? 20 : 18,
                  color: isEmpty ? AppColors.slate400 : item.color,
                ),
              ),
              SizedBox(height: isWide ? 10 : 8),
              Text(
                BengaliDigits.toBengali(item.count),
                style: AppTypography.headingMedium.copyWith(
                  color: countColor,
                  fontWeight: FontWeight.w800,
                  fontSize: isWide ? 22 : 19,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  item.label,
                  style: AppTypography.bodySmall.copyWith(
                    fontSize: isWide ? 13 : 12,
                    fontWeight: FontWeight.w600,
                    color: labelColor,
                  ),
                  maxLines: 1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashboardStatusItem {
  final String label;
  final int count;
  final Color color;
  final IconData icon;
  final String? filterKey;
  final VoidCallback? onTap;

  const _DashboardStatusItem({
    required this.label,
    required this.count,
    required this.color,
    required this.icon,
    this.filterKey,
    this.onTap,
  });
}
