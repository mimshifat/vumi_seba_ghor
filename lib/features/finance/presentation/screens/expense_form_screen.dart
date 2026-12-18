import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/demo/demo_data.dart';
import '../../../../core/errors/app_failure.dart';
import '../../../../core/utils/bengali_digits.dart';
import '../../../../core/utils/money.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_dialog_action_row.dart';
import '../../../../core/widgets/app_field_label.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../../core/widgets/money_field.dart';
import '../../../applications/presentation/providers/application_providers.dart';
import '../../../settings/presentation/providers/settings_providers.dart';
import '../providers/finance_providers.dart';

class ExpenseFormScreen extends ConsumerStatefulWidget {
  final String? defaultApplicationId;
  final String? defaultApplicationTitle;
  final DemoExpense? existingExpense;
  final bool amountOnly;

  const ExpenseFormScreen({
    super.key,
    this.defaultApplicationId,
    this.defaultApplicationTitle,
    this.existingExpense,
    this.amountOnly = false,
  });

  @override
  ConsumerState<ExpenseFormScreen> createState() => _ExpenseFormScreenState();
}

class _ExpenseFormScreenState extends ConsumerState<ExpenseFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();

  bool _isGeneralExpense = false;
  String? _selectedAppId;
  String? _selectedCategory;
  DateTime _expenseDate = DateTime.now();

  bool get _isEditing => widget.existingExpense != null;
  bool get _isAmountOnly =>
      _isEditing &&
      (widget.amountOnly || widget.existingExpense!.isStatusExpense);

  @override
  void initState() {
    super.initState();
    final existing = widget.existingExpense;
    if (existing != null) {
      _isGeneralExpense = existing.isGeneral;
      _selectedAppId = widget.defaultApplicationId ?? existing.applicationId;
      _amountController.text = existing.amount.inTaka.toString();
      _selectedCategory = existing.category;
      _expenseDate = existing.date;
      _noteController.text = existing.note ?? '';
    } else {
      _selectedAppId = widget.defaultApplicationId;
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _showAddCategoryDialog() {
    final catController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_isGeneralExpense
            ? 'নতুন সাধারণ খরচের খাত'
            : 'নতুন কাজের খরচের খাত'),
        content: TextField(
          controller: catController,
          autofocus: true,
          decoration: const InputDecoration(
            label: AppFieldLabel.inline(label: 'খাতের নাম', isRequired: true),
            hintText: 'যেমন: কম্পিউটার মেরামত বা আপ্যায়ন',
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(
            AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.lg),
        actions: [
          AppDialogActionRow(
            confirmText: 'যোগ করুন',
            onConfirm: () async {
              final newCat = catController.text.trim();
              if (newCat.isNotEmpty) {
                await ref
                    .read(categoryControllerProvider.notifier)
                    .createExpenseCategory(
                      name: newCat,
                      isGeneral: _isGeneralExpense,
                    );
                setState(() {
                  _selectedCategory = newCat;
                });
                if (ctx.mounted) Navigator.pop(ctx);
              }
            },
          ),
        ],
      ),
    );
  }

  int _parsedEnteredTaka() {
    final cleaned = BengaliDigits.toEnglish(
      _amountController.text.replaceAll(',', '').replaceAll('৳', '').trim(),
    );
    final parsed = int.tryParse(cleaned) ?? 0;
    return parsed > 0 ? parsed : 0;
  }

  Money _otherExpenseAmount(DemoApplication app) {
    if (!_isEditing) return app.expenseAmount;
    final rawOther = app.expenseAmount - widget.existingExpense!.amount;
    return rawOther.isPositive ? rawOther : Money.zero;
  }

  Widget _buildAppFinanceBrief(String label, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTypography.bodySmall.copyWith(
            fontSize: 11,
            color: AppColors.textMuted,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: AppTypography.titleMedium.copyWith(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }

  Future<void> _saveExpense() async {
    if (!_formKey.currentState!.validate()) return;

    final raw =
        _amountController.text.replaceAll(',', '').replaceAll('৳', '').trim();
    final taka = int.tryParse(BengaliDigits.toEnglish(raw)) ?? 0;
    if (taka <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('অনুগ্রহ করে খরচের সঠিক পরিমাণ লিখুন'),
            backgroundColor: AppColors.rose),
      );
      return;
    }

    if (!_isGeneralExpense && _selectedAppId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('অনুগ্রহ করে সংশ্লিষ্ট আবেদনটি নির্বাচন করুন'),
            backgroundColor: AppColors.rose),
      );
      return;
    }

    final categoryToSave = _selectedCategory ??
        (_isGeneralExpense ? 'দোকান ভাড়া' : 'সরকারি ফি');
    final trimmedNote = _noteController.text.trim();
    final noteToSave = trimmedNote.isNotEmpty ? trimmedNote : null;

    try {
      dynamic savedExpense;
      if (_isEditing) {
        savedExpense =
            await ref.read(financeControllerProvider.notifier).updateExpense(
                  id: widget.existingExpense!.id,
                  applicationId: _isGeneralExpense ? null : _selectedAppId,
                  amountPaisa: Money.fromTaka(taka).paisa,
                  category: categoryToSave,
                  date: _expenseDate,
                  note: noteToSave,
                );
      } else if (_isGeneralExpense) {
        savedExpense =
            await ref.read(financeControllerProvider.notifier).addGeneralExpense(
                  amountPaisa: Money.fromTaka(taka).paisa,
                  category: categoryToSave,
                  date: _expenseDate,
                  note: noteToSave,
                );
      } else {
        savedExpense = await ref
            .read(financeControllerProvider.notifier)
            .addApplicationExpense(
              applicationId: _selectedAppId!,
              amountPaisa: Money.fromTaka(taka).paisa,
              category: categoryToSave,
              date: _expenseDate,
              note: noteToSave,
            );
      }

      if (savedExpense == null) {
        if (!mounted) return;
        final controllerState = ref.read(financeControllerProvider);
        final err = controllerState.error;
        final errMsg = err is AppFailure
            ? err.message
            : (err?.toString() ??
                'খরচ সংরক্ষণে সমস্যা হয়েছে। অনুগ্রহ করে আবার চেষ্টা করুন।');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errMsg),
            backgroundColor: AppColors.rose,
          ),
        );
        return;
      }

      if (!mounted) return;

      ref.invalidate(allUnifiedTransactionsStreamProvider);
      ref.invalidate(unifiedTransactionsStreamProvider);
      ref.invalidate(applicationsWithFinancialsStreamProvider);
      if (_selectedAppId != null) {
        ref.invalidate(applicationExpensesProvider(_selectedAppId!));
        ref.invalidate(applicationWithFinancialsDetailProvider(_selectedAppId!));
        ref.invalidate(applicationFinancialsProvider(_selectedAppId!));
      }
      ref.invalidate(financialOverviewProvider);
      ref.invalidate(todayFinancialSnapshotProvider);
      ref.invalidate(thisMonthFinancialSnapshotProvider);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_isEditing
              ? '৳${BengaliDigits.toBengali(taka)} খরচের তথ্য হালনাগাদ হয়েছে!'
              : '৳${BengaliDigits.toBengali(taka)} খরচ সফলভাবে সংরক্ষিত হয়েছে!'),
          backgroundColor: AppColors.emerald,
        ),
      );

      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      final msg = e is AppFailure ? e.message : e.toString();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: AppColors.rose,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final allAppsAsync = ref.watch(applicationsWithFinancialsStreamProvider);
    final allApps = allAppsAsync.valueOrNull ?? const [];
    final isSaving = ref.watch(financeControllerProvider).isLoading;

    if (!_isEditing && _selectedAppId == null && allApps.isNotEmpty) {
      _selectedAppId = allApps.first.application.id;
    }

    final matchedItem =
        allApps.where((a) => a.application.id == _selectedAppId).firstOrNull;
    final app = matchedItem?.toDemoApplication();
    final dropdownValue =
        allApps.any((a) => a.application.id == _selectedAppId)
            ? _selectedAppId
            : null;
    final enteredTaka = _parsedEnteredTaka();
    final enteredMoney =
        enteredTaka > 0 ? Money.fromTaka(enteredTaka) : Money.zero;
    final otherExpense = app != null ? _otherExpenseAmount(app) : Money.zero;
    final projectedExpense = otherExpense + enteredMoney;
    final projectedIncome =
        app != null ? (app.receivedAmount - projectedExpense) : Money.zero;
    final showProjectedPreview =
        app != null && (_isEditing || enteredTaka > 0);

    final liveCategoriesAsync =
        ref.watch(expenseCategoriesStreamProvider(_isGeneralExpense));
    final liveCatList = liveCategoriesAsync.valueOrNull?.map((c) => c.name).toList();
    final baseCategories = (liveCatList != null && liveCatList.isNotEmpty)
        ? liveCatList
        : (_isGeneralExpense
            ? DemoStore.generalExpenseCategories
            : DemoStore.applicationExpenseCategories);

    final categories = <String>[
      if (_isEditing &&
          widget.existingExpense != null &&
          _isGeneralExpense == widget.existingExpense!.isGeneral &&
          !baseCategories.contains(widget.existingExpense!.category))
        widget.existingExpense!.category,
      ...baseCategories,
    ];

    if (_selectedCategory == null || !categories.contains(_selectedCategory)) {
      _selectedCategory = categories.first;
    }

    final statusLabel = widget.existingExpense?.statusName?.trim();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(_isEditing ? 'খরচের তথ্য সম্পাদনা' : 'খরচ যোগ করুন'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.base),
          children: [
            // Segmented Control: Work Expense vs General Expense
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: AppColors.slate200,
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: _isEditing
                          ? null
                          : () => setState(() {
                                _isGeneralExpense = false;
                                _selectedCategory = null;
                              }),
                      borderRadius:
                          BorderRadius.circular(AppSpacing.radiusMd - 2),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: !_isGeneralExpense
                              ? Colors.white
                              : Colors.transparent,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusMd - 2),
                          boxShadow: !_isGeneralExpense
                              ? [
                                  const BoxShadow(
                                    color: Colors.black12,
                                    blurRadius: 4,
                                    offset: Offset(0, 1),
                                  )
                                ]
                              : null,
                        ),
                        child: Text(
                          'নির্দিষ্ট কাজের খরচ',
                          style: TextStyle(
                            color: !_isGeneralExpense
                                ? AppColors.primary
                                : AppColors.textSecondary,
                            fontWeight: !_isGeneralExpense
                                ? FontWeight.w700
                                : FontWeight.w500,
                            fontFamily: AppTypography.fontFamily,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: InkWell(
                      onTap: _isEditing
                          ? null
                          : () => setState(() {
                                _isGeneralExpense = true;
                                _selectedCategory = null;
                              }),
                      borderRadius:
                          BorderRadius.circular(AppSpacing.radiusMd - 2),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _isGeneralExpense
                              ? Colors.white
                              : Colors.transparent,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusMd - 2),
                          boxShadow: _isGeneralExpense
                              ? [
                                  const BoxShadow(
                                    color: Colors.black12,
                                    blurRadius: 4,
                                    offset: Offset(0, 1),
                                  )
                                ]
                              : null,
                        ),
                        child: Text(
                          'দোকানের সাধারণ খরচ',
                          style: TextStyle(
                            color: _isGeneralExpense
                                ? AppColors.primary
                                : AppColors.textSecondary,
                            fontWeight: _isGeneralExpense
                                ? FontWeight.w700
                                : FontWeight.w500,
                            fontFamily: AppTypography.fontFamily,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.base),

            // Target Application if application-specific
            if (!_isGeneralExpense) ...[
              Container(
                padding: const EdgeInsets.all(AppSpacing.base),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppFieldLabel(
                      label: _isEditing
                          ? 'সংশ্লিষ্ট আবেদন'
                          : 'সংশ্লিষ্ট আবেদন নির্বাচন',
                      isRequired: !_isEditing,
                    ),
                    const SizedBox(height: AppSpacing.xs + 2),
                    if (_isEditing && dropdownValue == null)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 13),
                        decoration: BoxDecoration(
                          color: AppColors.slate50,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusMd),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Text(
                          widget.defaultApplicationTitle ??
                              widget.existingExpense?.applicationTitle ??
                              'সংশ্লিষ্ট আবেদন',
                          style: AppTypography.bodyMedium
                              .copyWith(fontWeight: FontWeight.w600),
                        ),
                      )
                    else
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: AppColors.slate50,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusMd),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: dropdownValue,
                            isExpanded: true,
                            items: allApps.map((item) {
                              final a = item.application;
                              return DropdownMenuItem(
                                value: a.id,
                                child: Text(
                                  '${a.applicantName} (${a.workType})',
                                  style: AppTypography.bodyMedium
                                      .copyWith(fontWeight: FontWeight.w600),
                                ),
                              );
                            }).toList(),
                            onChanged: _isEditing
                                ? null
                                : (val) {
                                    if (val != null) {
                                      setState(() => _selectedAppId = val);
                                    }
                                  },
                          ),
                        ),
                      ),
                    if (statusLabel != null && statusLabel.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppColors.getStatusColor(statusLabel)
                              .withValues(alpha: 0.10),
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusSm),
                          border: Border.all(
                            color: AppColors.getStatusColor(statusLabel)
                                .withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: AppColors.getStatusColor(statusLabel),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'খরচের ধাপ (স্ট্যাটাস): $statusLabel',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.getStatusColor(statusLabel),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (app != null) ...[
                      const SizedBox(height: AppSpacing.md),
                      const Divider(),
                      const SizedBox(height: AppSpacing.sm),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _buildAppFinanceBrief(
                            'মোট আদায়',
                            app.receivedAmount.formatBengali(),
                            AppColors.emerald,
                          ),
                          _buildAppFinanceBrief(
                            'বর্তমান মোট খরচ',
                            app.expenseAmount.formatBengali(),
                            AppColors.rose,
                          ),
                          _buildAppFinanceBrief(
                            'প্রকৃত ইনকাম',
                            app.actualIncome.formatBengali(),
                            app.actualIncome.isNegative
                                ? AppColors.rose
                                : AppColors.emeraldDark,
                          ),
                        ],
                      ),
                      if (showProjectedPreview) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: AppColors.roseSurface.withValues(alpha: 0.6),
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusMd),
                            border: Border.all(
                              color: AppColors.rose.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: _buildAppFinanceBrief(
                                  _isEditing
                                      ? 'সংশোধনের পর মোট খরচ'
                                      : 'খরচের পর মোট খরচ',
                                  projectedExpense.formatBengali(),
                                  AppColors.rose,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _buildAppFinanceBrief(
                                  'নতুন প্রকৃত ইনকাম',
                                  projectedIncome.formatBengali(),
                                  projectedIncome.isNegative
                                      ? AppColors.rose
                                      : AppColors.emeraldDark,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.base),
            ],

            // Amount & Category Container
            Container(
              padding: const EdgeInsets.all(AppSpacing.base),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  MoneyField(
                    label: 'খরচের পরিমাণ (টাকা)',
                    hint: '০',
                    controller: _amountController,
                    isRequired: true,
                    showQuickChips: true,
                    onAmountChanged: (_) => setState(() {}),
                  ),
                  if (_isAmountOnly) ...[
                    const SizedBox(height: AppSpacing.md),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: AppColors.slate50,
                        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                        border: Border.all(color: AppColors.slate200),
                      ),
                      child: Text(
                        'খাত: $_selectedCategory • তারিখ: ${BengaliDigits.toBengali('${_expenseDate.day}/${_expenseDate.month}/${_expenseDate.year}')}${_noteController.text.trim().isNotEmpty ? ' • ${_noteController.text.trim()}' : ''}',
                        style: AppTypography.bodySmall.copyWith(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ] else ...[
                    const SizedBox(height: AppSpacing.lg),

                    // Category Selector with + Add button
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const AppFieldLabel(
                          label: 'খরচের খাত / ক্যাটাগরি',
                          isRequired: true,
                        ),
                        InkWell(
                          onTap: _showAddCategoryDialog,
                          child: Text(
                            '+ নতুন খাত',
                            style: AppTypography.labelMedium
                                .copyWith(color: AppColors.primary),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs + 2),

                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: categories.map((cat) {
                        final isSelected = _selectedCategory == cat;
                        return ChoiceChip(
                          label: Text(cat),
                          selected: isSelected,
                          onSelected: (sel) {
                            if (sel) setState(() => _selectedCategory = cat);
                          },
                          selectedColor: AppColors.roseSurface,
                          backgroundColor: AppColors.slate100,
                          labelStyle: TextStyle(
                            color: isSelected
                                ? AppColors.rose
                                : AppColors.textSecondary,
                            fontWeight:
                                isSelected ? FontWeight.w700 : FontWeight.w500,
                            fontSize: 12,
                            fontFamily: AppTypography.fontFamily,
                          ),
                          side: BorderSide(
                            color: isSelected
                                ? AppColors.rose
                                : AppColors.border,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusPill),
                          ),
                        );
                      }).toList(),
                    ),

                    const SizedBox(height: AppSpacing.lg),

                    // Expense Date
                    const AppFieldLabel(
                      label: 'খরচের তারিখ',
                      isRequired: true,
                    ),
                    const SizedBox(height: AppSpacing.xs + 2),
                    InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _expenseDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) {
                          setState(() => _expenseDate = picked);
                        }
                      },
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 13),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusMd),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.calendar_today_outlined,
                                size: 16, color: AppColors.rose),
                            const SizedBox(width: AppSpacing.sm),
                            Text(
                              BengaliDigits.toBengali(
                                  '${_expenseDate.day}/${_expenseDate.month}/${_expenseDate.year}'),
                              style: AppTypography.bodyMedium
                                  .copyWith(fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: AppSpacing.md),

                    // Note
                    AppTextField(
                      label: 'বিবরণ বা ভাউচার নোট',
                      hint: 'যেমন: খতিয়ান ড্রাফটিং ফি, সার্ভেয়ার বকশিশ ইত্যাদি',
                      controller: _noteController,
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.xl),

            AppButton(
              text: _isEditing
                  ? 'পরিবর্তন সংরক্ষণ করুন'
                  : 'খরচ সংরক্ষণ করুন',
              icon: Icons.check_circle_outline,
              isLoading: isSaving,
              onPressed: isSaving ? null : _saveExpense,
            ),
          ],
        ),
      ),
    );
  }
}
