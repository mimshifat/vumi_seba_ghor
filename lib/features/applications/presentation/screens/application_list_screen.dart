import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/demo/demo_data.dart';
import '../../../../core/utils/bengali_digits.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/widgets/app_floating_button.dart';
import '../../../../core/widgets/app_search_bar.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/filter_bottom_sheet.dart';
import '../../../offices/presentation/providers/office_providers.dart';
import '../../../settings/presentation/providers/settings_providers.dart';
import '../providers/application_providers.dart';
import '../providers/proposal_print_providers.dart';
import '../widgets/application_card.dart';
import 'application_create_screen.dart';
import 'proposal_print_queue_screen.dart';

class ApplicationListScreen extends ConsumerStatefulWidget {
  final String? initialStatusFilter;

  const ApplicationListScreen({super.key, this.initialStatusFilter});

  @override
  ConsumerState<ApplicationListScreen> createState() =>
      _ApplicationListScreenState();
}

class _ApplicationListScreenState extends ConsumerState<ApplicationListScreen> {
  static const List<String> _beforeHearingStatusFilters = [
    'আবেদন',
    'প্রস্তাব প্রেরণ',
  ];

  static const List<String> _afterHearingStatusFilters = [
    'মঞ্জুর',
    'নামঞ্জুর',
    'ডিসিআর প্রস্তুত',
    'অপেক্ষমাণ',
    'আপত্তি',
    'সংশোধন প্রয়োজন',
  ];

  final _searchController = TextEditingController();
  late FilterCriteria _criteria;

  @override
  void initState() {
    super.initState();
    final quickKey = widget.initialStatusFilter != null
        ? _statusToQuickKey(widget.initialStatusFilter!)
        : null;
    final isCustomStatus = quickKey != null &&
        quickKey != 'all' &&
        quickKey != 'ongoing' &&
        quickKey != 'hearing' &&
        quickKey != 'has_due' &&
        quickKey != 'completed';

    if (widget.initialStatusFilter != null) {
      _criteria = FilterCriteria(
        selectedStatus: isCustomStatus ? widget.initialStatusFilter : null,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final notifier = ref.read(applicationFilterProvider.notifier);
        notifier.setQuickFilterKey(quickKey);
        notifier.setSelectedStatus(
          isCustomStatus ? widget.initialStatusFilter : null,
        );
      });
    } else {
      final existing = ref.read(applicationFilterProvider);
      _searchController.text = existing.searchQuery;
      _criteria = FilterCriteria(
        selectedStatus: existing.selectedStatus,
        selectedWorkType: existing.selectedWorkType,
        selectedOffice: existing.selectedOffice,
        dueStatus: existing.dueStatus,
        sortBy: existing.sortBy,
      );
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _statusToQuickKey(String status) {
    if (status == 'সম্পন্ন') return 'completed';
    if (status == 'শুনানি') return 'hearing';
    return status;
  }

  String? _quickKeyToStatus(String? quickKey) {
    switch (quickKey) {
      case 'hearing':
        return 'শুনানি';
      case 'completed':
        return 'সম্পন্ন';
      case null:
      case 'all':
      case 'ongoing':
      case 'has_due':
        return null;
      default:
        return quickKey;
    }
  }

  void _openFilterBottomSheet() {
    final activeWorkTypes = ref
            .read(workTypesStreamProvider)
            .valueOrNull
            ?.map((w) => w.name)
            .toList() ??
        DemoStore.workTypes;
    final usedWorkTypes = (ref
                .read(applicationsWithFinancialsStreamProvider)
                .valueOrNull ??
            [])
        .map((a) => a.application.workType.trim())
        .where((w) => w.isNotEmpty);
    final workTypes = <String>{...activeWorkTypes, ...usedWorkTypes}.toList();
    final offices = ref
            .read(officesStreamProvider)
            .valueOrNull
            ?.map((o) => o.name)
            .toList() ??
        DemoStore.offices.map((o) => o.name).toList();

    final filterState = ref.read(applicationFilterProvider);
    final sheetInitialCriteria = FilterCriteria(
      selectedStatus: _criteria.selectedStatus ??
          _quickKeyToStatus(filterState.quickFilterKey),
      selectedWorkType: _criteria.selectedWorkType,
      selectedOffice: _criteria.selectedOffice,
      dueStatus: (_criteria.dueStatus == 'all' &&
              filterState.quickFilterKey == 'has_due')
          ? 'has_due'
          : _criteria.dueStatus,
      sortBy: _criteria.sortBy,
    );

    FilterBottomSheet.show(
      context,
      initialCriteria: sheetInitialCriteria,
      availableStatuses: DemoStore.statuses,
      availableWorkTypes: workTypes,
      availableOffices: offices,
      onApply: (updated) {
        setState(() {
          _criteria = updated;
        });
        final notifier = ref.read(applicationFilterProvider.notifier);
        notifier.setCriteria(updated);
        if (updated.selectedStatus != null) {
          notifier.setQuickFilterKey(_statusToQuickKey(updated.selectedStatus!));
        } else {
          final currentQuick =
              ref.read(applicationFilterProvider).quickFilterKey;
          if (updated.dueStatus == 'has_due') {
            if (currentQuick != 'ongoing') {
              notifier.setQuickFilterKey('has_due');
            }
          } else if (currentQuick == 'has_due' ||
              (currentQuick != 'all' && currentQuick != 'ongoing')) {
            notifier.setQuickFilterKey('all');
          }
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final allAppsAsync = ref.watch(applicationsWithFinancialsStreamProvider);
    final allApps = allAppsAsync.valueOrNull ?? const [];
    final filteredApps = ref.watch(filteredApplicationsProvider);
    final filterState = ref.watch(applicationFilterProvider);

    final statusCounts = <String, int>{};
    for (final app in allApps) {
      final st = app.application.status;
      statusCounts[st] = (statusCounts[st] ?? 0) + 1;
    }

    final ongoingCount = allApps
        .where((a) =>
            a.application.status != 'সম্পন্ন' &&
            a.application.status != 'নামঞ্জুর' &&
            a.application.status != 'বাতিল')
        .length;
    final hearingCount = statusCounts['শুনানি'] ?? 0;
    final dueCount = allApps.where((a) => a.effectiveDue.isPositive).length;
    final completedCount = statusCounts['সম্পন্ন'] ?? 0;
    final remainingStatuses = DemoStore.statuses
        .where((s) =>
            s != 'শুনানি' &&
            s != 'সম্পন্ন' &&
            !_beforeHearingStatusFilters.contains(s) &&
            !_afterHearingStatusFilters.contains(s))
        .toList();
    final pendingProposalCount =
        ref.watch(pendingProposalCandidatesStreamProvider).valueOrNull?.length ??
            0;
    final isProposalFilterActive =
        filterState.quickFilterKey == 'প্রস্তাব প্রেরণ' ||
            filterState.selectedStatus == 'প্রস্তাব প্রেরণ';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('সকল আবেদন ও ফাইল'),
        actions: [
          IconButton(
            tooltip: 'প্রস্তাব প্রেরণ PDF তালিকা',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                    builder: (ctx) => const ProposalPrintQueueScreen()),
              );
            },
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                const Icon(
                  Icons.picture_as_pdf_outlined,
                  color: AppColors.primary,
                ),
                if (pendingProposalCount > 0)
                  Positioned(
                    right: -5,
                    top: -4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.rose,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        BengaliDigits.toBengali(pendingProposalCount),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.add_circle_outline, color: AppColors.primary),
            tooltip: 'নতুন আবেদন',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                    builder: (ctx) => const ApplicationCreateScreen()),
              );
            },
          ),
        ],
      ),
      floatingActionButton: AppFloatingButton(
        label: 'নতুন আবেদন',
        icon: Icons.add,
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute(
                builder: (ctx) => const ApplicationCreateScreen()),
          );
        },
      ),
      body: ResponsiveContainer(
        maxWidth: ResponsiveBreakpoints.maxContentWidth,
        child: Column(
          children: [
            // Search & Filter header
            Container(
              padding: EdgeInsets.fromLTRB(
                  context.isWide ? AppSpacing.xl : AppSpacing.base,
                  AppSpacing.sm,
                  context.isWide ? AppSpacing.xl : AppSpacing.base,
                  AppSpacing.sm),
              color: Colors.white,
              child: Column(
                children: [
                  AppSearchBar(
                    controller: _searchController,
                    hint: 'গ্রাহক নাম, মোবাইল, আবেদন বা কেস নং...',
                    activeFilterCount: _criteria.activeCount,
                    onChanged: (val) {
                      ref
                          .read(applicationFilterProvider.notifier)
                          .setSearchQuery(val);
                    },
                    onClear: () {
                      _searchController.clear();
                      ref
                          .read(applicationFilterProvider.notifier)
                          .setSearchQuery('');
                    },
                    onFilterTap: _openFilterBottomSheet,
                  ),
                  const SizedBox(height: AppSpacing.sm),

                  // Fast High-Efficiency Filter Chips
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildQuickFilterPill(
                          key: 'all',
                          label:
                              'সব (${BengaliDigits.toBengali(allApps.length)})',
                          color: AppColors.primary,
                          currentKey: filterState.quickFilterKey,
                        ),
                        if (ongoingCount > 0 ||
                            filterState.quickFilterKey == 'ongoing')
                          _buildQuickFilterPill(
                            key: 'ongoing',
                            label:
                                'চলমান (${BengaliDigits.toBengali(ongoingCount)})',
                            color: AppColors.primary,
                            currentKey: filterState.quickFilterKey,
                          ),
                        ..._buildStatusFilterPills(
                          _beforeHearingStatusFilters,
                          statusCounts,
                          filterState.quickFilterKey,
                        ),
                        if (hearingCount > 0 ||
                            filterState.quickFilterKey == 'hearing')
                          _buildQuickFilterPill(
                            key: 'hearing',
                            label:
                                'শুনানি (${BengaliDigits.toBengali(hearingCount)})',
                            color: const Color(0xFF8B5CF6),
                            currentKey: filterState.quickFilterKey,
                          ),
                        ..._buildStatusFilterPills(
                          [..._afterHearingStatusFilters, ...remainingStatuses],
                          statusCounts,
                          filterState.quickFilterKey,
                        ),
                        if (completedCount > 0 ||
                            filterState.quickFilterKey == 'completed')
                          _buildQuickFilterPill(
                            key: 'completed',
                            label:
                                'সম্পন্ন (${BengaliDigits.toBengali(completedCount)})',
                            color: AppColors.emerald,
                            currentKey: filterState.quickFilterKey,
                          ),
                        if (dueCount > 0 ||
                            filterState.quickFilterKey == 'has_due')
                          _buildQuickFilterPill(
                            key: 'has_due',
                            label:
                                'বকেয়া আছে (${BengaliDigits.toBengali(dueCount)})',
                            color: AppColors.rose,
                            currentKey: filterState.quickFilterKey,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Active criteria indicator bar (when advanced filter used)
            if (_criteria.activeCount > 0)
              Container(
                padding: EdgeInsets.symmetric(
                    horizontal:
                        context.isWide ? AppSpacing.xl : AppSpacing.base,
                    vertical: 8),
                color: AppColors.primarySurface,
                child: Row(
                  children: [
                    const Icon(Icons.tune, size: 14, color: AppColors.primary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            if (_criteria.selectedStatus != null)
                              _buildActivePill(
                                  'অবস্থা: ${_criteria.selectedStatus}', () {
                                final removed = _criteria.selectedStatus;
                                setState(() => _criteria.selectedStatus = null);
                                final notifier = ref
                                    .read(applicationFilterProvider.notifier);
                                notifier.setSelectedStatus(null);
                                if (removed != null &&
                                    filterState.quickFilterKey ==
                                        _statusToQuickKey(removed)) {
                                  notifier.setQuickFilterKey('all');
                                }
                              }),
                            if (_criteria.selectedWorkType != null)
                              _buildActivePill(
                                  'কাজের ধরন: ${_criteria.selectedWorkType}',
                                  () {
                                setState(
                                    () => _criteria.selectedWorkType = null);
                                ref
                                    .read(applicationFilterProvider.notifier)
                                    .setSelectedWorkType(null);
                              }),
                            if (_criteria.selectedOffice != null)
                              _buildActivePill(
                                  'অফিস: ${_criteria.selectedOffice}', () {
                                setState(
                                    () => _criteria.selectedOffice = null);
                                ref
                                    .read(applicationFilterProvider.notifier)
                                    .setSelectedOffice(null);
                              }),
                            if (_criteria.dueStatus != null &&
                                _criteria.dueStatus != 'all')
                              _buildActivePill(
                                _criteria.dueStatus == 'has_due'
                                    ? 'বকেয়া আছে'
                                    : 'পরিশোধিত',
                                () {
                                  setState(() => _criteria.dueStatus = 'all');
                                  final notifier = ref
                                      .read(applicationFilterProvider.notifier);
                                  notifier.setDueStatus('all');
                                  if (filterState.quickFilterKey == 'has_due') {
                                    notifier.setQuickFilterKey('all');
                                  }
                                },
                              ),
                            if (_criteria.sortBy != 'newest')
                              _buildActivePill(
                                'বাছাই: ${_getSortLabel(_criteria.sortBy)}',
                                () {
                                  setState(() => _criteria.sortBy = 'newest');
                                  ref
                                      .read(applicationFilterProvider.notifier)
                                      .setSortBy('newest');
                                },
                              ),
                          ],
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () {
                        setState(() {
                          _searchController.clear();
                          _criteria.clear();
                        });
                        ref
                            .read(applicationFilterProvider.notifier)
                            .clearFilters();
                      },
                      child: Text(
                        'রিসেট',
                        style: AppTypography.bodySmall.copyWith(
                            color: AppColors.rose,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),

            // প্রস্তাব প্রেরণ স্ট্যাটাস সিলেক্ট করা থাকলে এবং নতুন কেস প্রিন্ট বাকি থাকলে PDF প্রিন্ট ব্যানার
            if (isProposalFilterActive && pendingProposalCount > 0)
              Container(
                margin: EdgeInsets.fromLTRB(
                  context.isWide ? AppSpacing.xl : AppSpacing.base,
                  AppSpacing.sm,
                  context.isWide ? AppSpacing.xl : AppSpacing.base,
                  0,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primarySurface,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.picture_as_pdf_outlined,
                      color: AppColors.primary,
                      size: 20,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        'প্রিন্ট বাকি আছে: নতুন ${BengaliDigits.toBengali(pendingProposalCount)} টি কেস',
                        style: AppTypography.bodySmall.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (ctx) =>
                                const ProposalPrintQueueScreen(),
                          ),
                        );
                      },
                      child: const Text(
                        'PDF প্রিন্ট',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),

            // Count summary bar
            Padding(
              padding: EdgeInsets.symmetric(
                  horizontal:
                      context.isWide ? AppSpacing.xl : AppSpacing.base,
                  vertical: AppSpacing.sm),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'মোট দেখানো হচ্ছে: ${BengaliDigits.toBengali(filteredApps.length)} টি ফাইল',
                    style: AppTypography.bodySmall.copyWith(
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  InkWell(
                    onTap: _openFilterBottomSheet,
                    child: Row(
                      children: [
                        const Icon(Icons.sort,
                            size: 14, color: AppColors.slate500),
                        const SizedBox(width: 4),
                        Text(
                          _getSortLabel(_criteria.sortBy),
                          style: AppTypography.bodySmall.copyWith(
                              color: AppColors.textSecondary, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Application Cards List (১ কলাম বা ২ কলাম গ্রিড)
            Expanded(
              child: filteredApps.isEmpty
                  ? EmptyState(
                      icon: Icons.search_off,
                      title: 'কোনো আবেদন পাওয়া যায়নি',
                      message:
                          'অনুসন্ধানের শব্দ পরিবর্তন করুন অথবা ফিল্টার রিসেট করুন।',
                      actionText: 'সব ফিল্টার মুছুন',
                      onAction: () {
                        setState(() {
                          _searchController.clear();
                          _criteria.clear();
                        });
                        ref
                            .read(applicationFilterProvider.notifier)
                            .clearFilters();
                      },
                    )
                  : context.isWide
                      ? ListView.separated(
                          padding: const EdgeInsets.fromLTRB(
                              AppSpacing.xl, 0, AppSpacing.xl, 80),
                          itemCount: (filteredApps.length / 2).ceil(),
                          separatorBuilder: (ctx, i) =>
                              const SizedBox(height: AppSpacing.base),
                          itemBuilder: (ctx, rowIndex) {
                            final first = filteredApps[rowIndex * 2];
                            final hasSecond =
                                rowIndex * 2 + 1 < filteredApps.length;
                            final second = hasSecond
                                ? filteredApps[rowIndex * 2 + 1]
                                : null;

                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: ApplicationCard(
                                    application: first.toDemoApplication(),
                                    showFinancials: true,
                                    onRefresh: () {
                                      ref.invalidate(
                                          applicationsWithFinancialsStreamProvider);
                                    },
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.base),
                                if (second != null)
                                  Expanded(
                                    child: ApplicationCard(
                                      application: second.toDemoApplication(),
                                      showFinancials: true,
                                      onRefresh: () {
                                        ref.invalidate(
                                            applicationsWithFinancialsStreamProvider);
                                      },
                                    ),
                                  )
                                else
                                  const Expanded(child: SizedBox()),
                              ],
                            );
                          },
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(
                              AppSpacing.base, 0, AppSpacing.base, 80),
                          itemCount: filteredApps.length,
                          separatorBuilder: (ctx, i) =>
                              const SizedBox(height: AppSpacing.base),
                          itemBuilder: (ctx, i) {
                            final item = filteredApps[i];
                            return ApplicationCard(
                              application: item.toDemoApplication(),
                              showFinancials: true,
                              onRefresh: () {
                                ref.invalidate(
                                    applicationsWithFinancialsStreamProvider);
                              },
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildStatusFilterPills(
    List<String> statuses,
    Map<String, int> statusCounts,
    String? currentKey,
  ) {
    return statuses
        .where((st) => (statusCounts[st] ?? 0) > 0 || currentKey == st)
        .map((st) {
      final cnt = statusCounts[st] ?? 0;
      return _buildQuickFilterPill(
        key: st,
        label: '$st (${BengaliDigits.toBengali(cnt)})',
        color: AppColors.getStatusColor(st),
        currentKey: currentKey,
      );
    }).toList();
  }

  Widget _buildQuickFilterPill({
    required String key,
    required String label,
    required Color color,
    required String? currentKey,
  }) {
    final isSelected = currentKey == key;
    final selectedTextColor =
        Color.lerp(color, Colors.black, 0.22) ?? color;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: FilterChip(
        label: Text(label),
        selected: isSelected,
        showCheckmark: false,
        labelStyle: TextStyle(
          fontSize: 11.5,
          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          color: isSelected ? selectedTextColor : AppColors.textPrimary,
          fontFamily: AppTypography.fontFamily,
        ),
        backgroundColor: AppColors.slate100,
        selectedColor: color.withValues(alpha: 0.14),
        side: BorderSide(
          color: isSelected ? color : AppColors.border,
          width: 1,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
        ),
        onSelected: (_) {
          final nextKey = isSelected ? 'all' : key;
          final notifier = ref.read(applicationFilterProvider.notifier);
          notifier.setQuickFilterKey(nextKey);

          final isCustomStatusPill = key != 'all' &&
              key != 'ongoing' &&
              key != 'hearing' &&
              key != 'has_due' &&
              key != 'completed';
          final nextSelectedStatus =
              (!isSelected && isCustomStatusPill) ? key : null;
          setState(() {
            _criteria.selectedStatus = nextSelectedStatus;
          });
          notifier.setSelectedStatus(nextSelectedStatus);
        },
      ),
    );
  }

  Widget _buildActivePill(String label, VoidCallback onRemove) {
    return Container(
      margin: const EdgeInsets.only(right: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
        border: Border.all(color: AppColors.primaryLight),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
                fontSize: 11,
                color: AppColors.primary,
                fontWeight: FontWeight.w600),
          ),
          const SizedBox(width: 4),
          InkWell(
            onTap: onRemove,
            child: const Icon(Icons.close, size: 12, color: AppColors.slate500),
          ),
        ],
      ),
    );
  }

  String _getSortLabel(String key) {
    switch (key) {
      case 'oldest':
        return 'পুরাতন আগে';
      case 'due_desc':
        return 'সর্বোচ্চ বকেয়া';
      case 'name_asc':
        return 'নামের ক্রমে';
      default:
        return 'নতুন আগে';
    }
  }
}
