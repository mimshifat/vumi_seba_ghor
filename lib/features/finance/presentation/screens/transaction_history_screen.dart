import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/demo/demo_data.dart';
import '../../../../core/utils/bengali_digits.dart';
import '../../../../core/utils/money.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../applications/presentation/providers/application_providers.dart';
import '../providers/finance_providers.dart';
import 'expense_form_screen.dart';
import 'payment_form_screen.dart';

class TransactionHistoryScreen extends ConsumerStatefulWidget {
  final String? initialApplicationId;
  final String? initialTypeFilter;
  final String? initialDateFilter;
  final DateTimeRange? initialCustomDateRange;
  final int? initialMonth;
  final int? initialYear;

  const TransactionHistoryScreen({
    super.key,
    this.initialApplicationId,
    this.initialTypeFilter,
    this.initialDateFilter,
    this.initialCustomDateRange,
    this.initialMonth,
    this.initialYear,
  });

  @override
  ConsumerState<TransactionHistoryScreen> createState() =>
      _TransactionHistoryScreenState();
}

class _TransactionHistoryScreenState
    extends ConsumerState<TransactionHistoryScreen> {
  // Filter States
  String _typeFilter = 'all'; // 'all', 'appIncome', 'otherIncome', 'income', 'expense'
  String _dateFilter = 'all'; // 'all', 'today', 'month', 'year', 'custom'
  DateTimeRange? _customDateRange;
  int? _selectedMonth;
  int? _selectedYear;
  String? _selectedCategory;
  String? _selectedApplicationId;

  @override
  void initState() {
    super.initState();
    if (widget.initialApplicationId != null) {
      _selectedApplicationId = widget.initialApplicationId;
    }
    if (widget.initialTypeFilter != null) {
      _typeFilter = widget.initialTypeFilter!;
    }
    if (widget.initialDateFilter != null) {
      _dateFilter = widget.initialDateFilter!;
    }
    if (widget.initialCustomDateRange != null) {
      _customDateRange = widget.initialCustomDateRange;
    }
    _selectedMonth = widget.initialMonth;
    _selectedYear = widget.initialYear;
  }

  void _resetFilters() {
    setState(() {
      _typeFilter = 'all';
      _dateFilter = 'all';
      _customDateRange = null;
      _selectedMonth = null;
      _selectedYear = null;
      _selectedCategory = null;
      _selectedApplicationId = null;
    });
  }

  bool get _hasActiveFilters =>
      _typeFilter != 'all' ||
      _dateFilter != 'all' ||
      _selectedCategory != null ||
      _selectedApplicationId != null;

  TransactionSource _parseSource(String source) {
    switch (source) {
      case 'applicationPayment':
        return TransactionSource.applicationPayment;
      case 'applicationExpense':
        return TransactionSource.applicationExpense;
      case 'independentIncome':
        return TransactionSource.independentIncome;
      case 'generalExpense':
        return TransactionSource.generalExpense;
      case 'statusIncome':
      case 'statusFee':
        return TransactionSource.statusIncome;
      case 'statusExpense':
        return TransactionSource.statusExpense;
      default:
        return TransactionSource.generalExpense;
    }
  }

  List<DemoTransaction> _getAllTransactions() {
    final liveTx = ref.watch(allUnifiedTransactionsStreamProvider).valueOrNull;
    if (liveTx != null) {
      return liveTx.map((tx) {
        return DemoTransaction(
          id: tx.id ?? '',
          type: tx.type == 'income'
              ? TransactionType.income
              : TransactionType.expense,
          source: _parseSource(tx.source),
          amount: Money.fromPaisa(tx.amount),
          date: DateTime.fromMillisecondsSinceEpoch(tx.date),
          category: tx.category,
          applicationId: tx.applicationId,
          applicantName: tx.applicantName,
          customerName: tx.customerName,
          paymentMethod: tx.paymentMethod,
          statusHistoryId: tx.statusHistoryId,
          statusName: tx.statusName,
          note: tx.note,
        );
      }).toList();
    }
    return const [];
  }

  bool _isApplicationIncome(DemoTransaction tx) {
    return tx.isIncome &&
        (tx.source == TransactionSource.applicationPayment ||
            tx.source == TransactionSource.statusIncome ||
            (tx.applicationId != null && tx.applicationId!.trim().isNotEmpty));
  }

  bool _isOtherIncome(DemoTransaction tx) {
    return tx.isIncome && !_isApplicationIncome(tx);
  }

  String get _monthFilterLabel {
    final now = DateTime.now();
    if (_selectedMonth != null && _selectedYear != null) {
      if (_selectedMonth == now.month && _selectedYear == now.year) {
        return 'চলতি মাস';
      }
      const months = [
        'জানুয়ারি', 'ফেব্রুয়ারি', 'মার্চ', 'এপ্রিল', 'মে', 'জুন',
        'জুলাই', 'আগস্ট', 'সেপ্টেম্বর', 'অক্টোবর', 'নভেম্বর', 'ডিসেম্বর'
      ];
      final monthName = (_selectedMonth! >= 1 && _selectedMonth! <= 12)
          ? months[_selectedMonth! - 1]
          : 'মাস';
      return '$monthName ${BengaliDigits.toBengali(_selectedYear!)}';
    }
    return 'চলতি মাস';
  }

  List<DemoTransaction> _getFilteredTransactions() {
    final now = DateTime.now();

    return _getAllTransactions().where((tx) {
      // 1. Type Filter
      if (_typeFilter == 'income' && !tx.isIncome) return false;
      if (_typeFilter == 'expense' && !tx.isExpense) return false;
      if (_typeFilter == 'appIncome' && !_isApplicationIncome(tx)) return false;
      if (_typeFilter == 'otherIncome' && !_isOtherIncome(tx)) return false;

      // 2. Date Filter
      if (_dateFilter == 'today') {
        if (tx.date.year != now.year ||
            tx.date.month != now.month ||
            tx.date.day != now.day) {
          return false;
        }
      } else if (_dateFilter == 'month') {
        final targetYear = _selectedYear ?? now.year;
        final targetMonth = _selectedMonth ?? now.month;
        if (tx.date.year != targetYear || tx.date.month != targetMonth) {
          return false;
        }
      } else if (_dateFilter == 'year') {
        final targetYear = _selectedYear ?? now.year;
        if (tx.date.year != targetYear) {
          return false;
        }
      } else if (_dateFilter == 'custom' && _customDateRange != null) {
        final start = DateTime(_customDateRange!.start.year,
            _customDateRange!.start.month, _customDateRange!.start.day);
        final end = DateTime(_customDateRange!.end.year,
            _customDateRange!.end.month, _customDateRange!.end.day, 23, 59, 59);
        if (tx.date.isBefore(start) || tx.date.isAfter(end)) {
          return false;
        }
      }

      // 3. Category Filter
      if (_selectedCategory != null && tx.category != _selectedCategory) {
        return false;
      }

      // 4. Application Filter
      if (_selectedApplicationId != null &&
          tx.applicationId != _selectedApplicationId) {
        return false;
      }

      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(allUnifiedTransactionsStreamProvider);
    final filtered = _getFilteredTransactions();

    Money filteredTotalIncome = Money.zero;
    Money filteredTotalExpense = Money.zero;
    for (final tx in filtered) {
      if (tx.isIncome) filteredTotalIncome += tx.amount;
      if (tx.isExpense) filteredTotalExpense += tx.amount;
    }
    final filteredNet = filteredTotalIncome - filteredTotalExpense;

    final allAppsAsync = ref.watch(applicationsWithFinancialsStreamProvider);
    final allApps = allAppsAsync.valueOrNull ?? const [];

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('লেনদেন খাতা (ক্যাশবই)'),
        actions: [
          if (_hasActiveFilters)
            IconButton(
              icon: const Icon(Icons.filter_alt_off_outlined),
              tooltip: 'ফিল্টার রিসেট',
              onPressed: _resetFilters,
            ),
        ],
      ),
      body: Column(
        children: [
          // Filter Chips Header
          Container(
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.base, vertical: AppSpacing.sm),
            color: Colors.white,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  // Type Filter
                  _buildFilterPill(
                    label: 'সব লেনদেন',
                    isSelected: _typeFilter == 'all',
                    onTap: () => setState(() => _typeFilter = 'all'),
                  ),
                  _buildFilterPill(
                    label: 'আবেদন আয়',
                    isSelected: _typeFilter == 'appIncome',
                    color: const Color(0xFF2563EB),
                    icon: Icons.folder_shared_outlined,
                    onTap: () => setState(() => _typeFilter = 'appIncome'),
                  ),
                  _buildFilterPill(
                    label: 'অন্য আয়',
                    isSelected: _typeFilter == 'otherIncome',
                    color: AppColors.emerald,
                    icon: Icons.add_business_outlined,
                    onTap: () => setState(() => _typeFilter = 'otherIncome'),
                  ),
                  _buildFilterPill(
                    label: 'সব আয়',
                    isSelected: _typeFilter == 'income',
                    color: AppColors.emeraldDark,
                    onTap: () => setState(() => _typeFilter = 'income'),
                  ),
                  _buildFilterPill(
                    label: 'শুধু খরচ',
                    isSelected: _typeFilter == 'expense',
                    color: AppColors.rose,
                    icon: Icons.arrow_outward_rounded,
                    onTap: () => setState(() => _typeFilter = 'expense'),
                  ),

                  const SizedBox(width: AppSpacing.sm),
                  Container(width: 1, height: 20, color: AppColors.slate200),
                  const SizedBox(width: AppSpacing.sm),

                  // Date Filter
                  _buildFilterPill(
                    label: 'আজ',
                    isSelected: _dateFilter == 'today',
                    onTap: () => setState(() => _dateFilter = 'today'),
                  ),
                  _buildFilterPill(
                    label: _monthFilterLabel,
                    isSelected: _dateFilter == 'month',
                    onTap: () => setState(() {
                      _dateFilter = 'month';
                      _selectedMonth ??= DateTime.now().month;
                      _selectedYear ??= DateTime.now().year;
                    }),
                  ),
                  _buildFilterPill(
                    label: (_selectedYear != null && _selectedYear != DateTime.now().year)
                        ? '${BengaliDigits.toBengali(_selectedYear!)} সাল'
                        : 'চলতি বছর',
                    isSelected: _dateFilter == 'year',
                    onTap: () => setState(() {
                      _dateFilter = 'year';
                      _selectedYear ??= DateTime.now().year;
                    }),
                  ),
                  _buildFilterPill(
                    label: _customDateRange != null ? 'কাস্টম রেঞ্জ' : 'তারিখ রেঞ্জ...',
                    isSelected: _dateFilter == 'custom',
                    icon: Icons.calendar_today,
                    onTap: () async {
                      final picked = await showDateRangePicker(
                        context: context,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2035),
                        initialDateRange: _customDateRange,
                      );
                      if (picked != null) {
                        setState(() {
                          _customDateRange = picked;
                          _dateFilter = 'custom';
                        });
                      }
                    },
                  ),
                ],
              ),
            ),
          ),

          // Total Summary Strip
          Container(
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.base, vertical: 10),
            decoration: const BoxDecoration(
              color: Color(0xFFF8FAFC),
              border: Border(
                bottom: BorderSide(color: AppColors.border, width: 1),
              ),
            ),
            child: _buildSummaryStrip(
              filteredTotalIncome: filteredTotalIncome,
              filteredTotalExpense: filteredTotalExpense,
              filteredNet: filteredNet,
              count: filtered.length,
            ),
          ),

          // Transactions List
          Expanded(
            child: filtered.isEmpty
                ? EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: 'কোনো লেনদেন পাওয়া যায়নি',
                    message:
                        'নির্বাচিত ফিল্টারের সাথে কোনো আয় বা খরচের রেকর্ড মেলেনি।',
                    actionText: _hasActiveFilters ? 'ফিল্টার রিসেট করুন' : null,
                    onAction: _hasActiveFilters ? _resetFilters : null,
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(AppSpacing.base),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) =>
                        const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (ctx, idx) {
                      final tx = filtered[idx];
                      return _buildTransactionCard(tx, allApps);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransactionCard(
      DemoTransaction tx, List<dynamic> allApps) {
    final isIncome = tx.isIncome;
    final color = isIncome ? AppColors.emerald : AppColors.rose;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color.fromRGBO(15, 23, 42, 0.02),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isIncome ? Icons.arrow_downward : Icons.arrow_upward,
                  color: color,
                  size: 16,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tx.category,
                      style: AppTypography.titleMedium.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      (tx.statusName != null && tx.statusName!.trim().isNotEmpty)
                          ? '${tx.sourceDisplayName} (${tx.statusName!.trim()})'
                          : tx.sourceDisplayName,
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${isIncome ? '+' : '-'} ${tx.amount.formatBengali()}',
                    style: AppTypography.moneyMedium.copyWith(
                      color: color,
                      fontWeight: FontWeight.w800,
                      fontSize: 14.5,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    BengaliDigits.toBengali(
                        '${tx.date.day}/${tx.date.month}/${tx.date.year}'),
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.slate400,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (tx.applicantName != null ||
              tx.customerName != null ||
              tx.note != null) ...[
            const SizedBox(height: AppSpacing.xs),
            const Divider(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (tx.applicantName != null || tx.customerName != null)
                  Expanded(
                    child: Text(
                      'গ্রাহক: ${tx.applicantName ?? tx.customerName}',
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.slate700,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                if (tx.paymentMethod != null)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.slate100,
                      borderRadius:
                          BorderRadius.circular(AppSpacing.radiusXs),
                    ),
                    child: Text(
                      tx.paymentMethod!,
                      style: const TextStyle(
                          fontSize: 10.5, color: AppColors.slate600),
                    ),
                  ),
              ],
            ),
          ],
          if (tx.note != null && tx.note!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'নোট: ${tx.note!}',
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.slate500,
                fontSize: 11,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
          if ((tx.source == TransactionSource.applicationPayment ||
                  tx.source == TransactionSource.statusIncome) &&
              tx.applicationId != null &&
              tx.applicationId!.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  key: Key('tx_payment_edit_${tx.id}'),
                  icon: const Icon(Icons.edit_outlined, size: 15),
                  label: const Text('সম্পাদনা',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    minimumSize: const Size(0, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () {
                    final paymentToEdit = DemoPayment(
                      id: tx.id,
                      applicationId: tx.applicationId!,
                      amount: tx.amount,
                      date: tx.date,
                      method: tx.paymentMethod ?? 'নগদ',
                      note: tx.note,
                      statusHistoryId: tx.statusHistoryId,
                      statusName: tx.statusName,
                      isStatusFee: tx.source == TransactionSource.statusIncome,
                    );
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (ctx) => PaymentFormScreen(
                          defaultApplicationId: tx.applicationId,
                          defaultApplicantName: tx.applicantName,
                          existingPayment: paymentToEdit,
                        ),
                      ),
                    ).then((_) {
                      ref.invalidate(allUnifiedTransactionsStreamProvider);
                      ref.invalidate(applicationsWithFinancialsStreamProvider);
                    });
                  },
                ),
                const SizedBox(width: 4),
                TextButton.icon(
                  key: Key('tx_payment_delete_${tx.id}'),
                  icon: const Icon(Icons.delete_outline_rounded, size: 15),
                  label: const Text('মুছুন',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.rose,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    minimumSize: const Size(0, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () async {
                    final confirmed = await ConfirmDialog.show(
                      context,
                      title: 'জমার রেকর্ড মুছে ফেলবেন?',
                      message:
                          '${tx.amount.formatBengali()} টাকার এই জমার রেকর্ডটি মুছে যাবে এবং সংশ্লিষ্ট আবেদনের বকেয়ার হিসাব সমন্বয় হবে।',
                      confirmText: 'হ্যাঁ, মুছুন',
                      isDestructive: true,
                      icon: Icons.delete_outline_rounded,
                    );
                    if (confirmed != true || !mounted) return;
                    await ref.read(financeControllerProvider.notifier).deletePayment(
                          tx.id,
                          applicationId: tx.applicationId,
                        );
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('জমার রেকর্ডটি মুছে ফেলা হয়েছে।'),
                        backgroundColor: AppColors.rose,
                      ),
                    );
                  },
                ),
              ],
            ),
          ],
          if ((tx.source == TransactionSource.applicationExpense ||
                  tx.source == TransactionSource.statusExpense ||
                  tx.source == TransactionSource.generalExpense) &&
              tx.id.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  key: Key('tx_expense_edit_${tx.id}'),
                  icon: const Icon(Icons.edit_outlined, size: 15),
                  label: const Text('সম্পাদনা',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    minimumSize: const Size(0, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () {
                    final isGeneral =
                        tx.source == TransactionSource.generalExpense;
                    final expenseToEdit = DemoExpense(
                      id: tx.id,
                      applicationId: isGeneral ? null : tx.applicationId,
                      applicationTitle: tx.applicantName,
                      amount: tx.amount,
                      category: tx.category,
                      date: tx.date,
                      isGeneral: isGeneral,
                      note: tx.note,
                      statusHistoryId: tx.statusHistoryId,
                      statusName: tx.statusName,
                      isStatusExpense:
                          tx.source == TransactionSource.statusExpense,
                    );
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (ctx) => ExpenseFormScreen(
                          defaultApplicationId:
                              isGeneral ? null : tx.applicationId,
                          defaultApplicationTitle: tx.applicantName,
                          existingExpense: expenseToEdit,
                          amountOnly:
                              tx.source == TransactionSource.statusExpense,
                        ),
                      ),
                    ).then((_) {
                      ref.invalidate(allUnifiedTransactionsStreamProvider);
                      ref.invalidate(unifiedTransactionsStreamProvider);
                      ref.invalidate(applicationsWithFinancialsStreamProvider);
                    });
                  },
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFilterPill({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
    Color? color,
    IconData? icon,
  }) {
    final activeColor = color ?? AppColors.primary;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: isSelected
                ? activeColor.withValues(alpha: 0.12)
                : AppColors.slate100,
            borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
            border: Border.all(
              color: isSelected ? activeColor : Colors.transparent,
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon,
                    size: 13,
                    color: isSelected ? activeColor : AppColors.textSecondary),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected ? activeColor : AppColors.textPrimary,
                  fontFamily: AppTypography.fontFamily,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryStrip({
    required Money filteredTotalIncome,
    required Money filteredTotalExpense,
    required Money filteredNet,
    required int count,
  }) {
    if (_typeFilter == 'appIncome') {
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _buildSummaryBadge(
            'মোট আবেদন আয়',
            filteredTotalIncome.formatBengali(),
            const Color(0xFF2563EB),
            isBold: true,
          ),
          _buildSummaryBadge(
            'মোট লেনদেন',
            '${BengaliDigits.toBengali(count)} টি',
            AppColors.textSecondary,
          ),
          _buildSummaryBadge(
            'ধরন',
            'আবেদন কিস্তি ও ফি',
            const Color(0xFF2563EB),
          ),
        ],
      );
    } else if (_typeFilter == 'otherIncome') {
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _buildSummaryBadge(
            'মোট অন্য আয়',
            filteredTotalIncome.formatBengali(),
            AppColors.emerald,
            isBold: true,
          ),
          _buildSummaryBadge(
            'মোট লেনদেন',
            '${BengaliDigits.toBengali(count)} টি',
            AppColors.textSecondary,
          ),
          _buildSummaryBadge(
            'ধরন',
            'দোকান ও স্বতন্ত্র',
            AppColors.emerald,
          ),
        ],
      );
    } else if (_typeFilter == 'expense') {
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _buildSummaryBadge(
            'মোট খরচ',
            filteredTotalExpense.formatBengali(),
            AppColors.rose,
            isBold: true,
          ),
          _buildSummaryBadge(
            'মোট লেনদেন',
            '${BengaliDigits.toBengali(count)} টি',
            AppColors.textSecondary,
          ),
          _buildSummaryBadge(
            'খরচের হিসাব',
            'সকল ব্যয়',
            AppColors.rose,
          ),
        ],
      );
    } else if (_typeFilter == 'income') {
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _buildSummaryBadge(
            'মোট আয় (সকল)',
            filteredTotalIncome.formatBengali(),
            AppColors.emerald,
            isBold: true,
          ),
          _buildSummaryBadge(
            'মোট লেনদেন',
            '${BengaliDigits.toBengali(count)} টি',
            AppColors.textSecondary,
          ),
          _buildSummaryBadge(
            'আয়ের হিসাব',
            'ফাইল + অন্য আয়',
            AppColors.emerald,
          ),
        ],
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        _buildSummaryBadge(
          'মোট আয়',
          filteredTotalIncome.formatBengali(),
          AppColors.emerald,
        ),
        _buildSummaryBadge(
          'মোট খরচ',
          filteredTotalExpense.formatBengali(),
          AppColors.rose,
        ),
        _buildSummaryBadge(
          'নিট হিসাব',
          filteredNet.formatBengali(),
          filteredNet.isPositive ? AppColors.emerald : AppColors.rose,
          isBold: true,
        ),
      ],
    );
  }

  Widget _buildSummaryBadge(String title, String amount, Color color,
      {bool isBold = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: AppTypography.bodySmall
              .copyWith(fontSize: 10.5, color: AppColors.textMuted),
        ),
        Text(
          amount,
          style: TextStyle(
            fontSize: 13,
            fontWeight: isBold ? FontWeight.w800 : FontWeight.w700,
            color: color,
            fontFamily: AppTypography.fontFamily,
          ),
        ),
      ],
    );
  }
}
