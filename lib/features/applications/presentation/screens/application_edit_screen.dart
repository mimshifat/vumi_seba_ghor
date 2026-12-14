import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/demo/demo_data.dart';
import '../../../../core/errors/app_failure.dart';
import '../../../../core/utils/bengali_digits.dart';
import '../../../../core/utils/case_number_formatter.dart';
import '../../../../core/utils/money.dart';
import '../../../../core/utils/phone_input_formatter.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_dialog_action_row.dart';
import '../../../../core/widgets/app_field_label.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../../core/widgets/case_number_field.dart';
import '../../../../core/widgets/money_field.dart';
import '../../../offices/presentation/widgets/office_mouza_selector.dart';
import '../../../persons/presentation/providers/person_providers.dart';
import '../../../references/presentation/providers/reference_providers.dart';
import '../../../references/presentation/widgets/reference_selector_sheet.dart';
import '../../../settings/presentation/providers/settings_providers.dart';
import '../../data/services/land_portal_helper.dart';
import '../providers/application_providers.dart';

class ApplicationEditScreen extends ConsumerStatefulWidget {
  final DemoApplication application;

  const ApplicationEditScreen({super.key, required this.application});

  @override
  ConsumerState<ApplicationEditScreen> createState() =>
      _ApplicationEditScreenState();
}

class _ApplicationEditScreenState extends ConsumerState<ApplicationEditScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _addressController;
  late final TextEditingController _mouzaController;
  late final TextEditingController _appNumberController;
  late final TextEditingController _caseNumberController;
  late final TextEditingController _agreedAmountController;
  late final TextEditingController _portalPhoneController;
  late final TextEditingController _portalPasswordController;
  late final TextEditingController _notesController;

  String? _selectedPersonId;
  DemoReference? _selectedReference;
  late String _selectedWorkType;
  late String _selectedOffice;
  late DateTime _applicationDate;
  late bool _useSamePhoneForPortal;
  bool _obscurePortalPassword = true;

  @override
  void initState() {
    super.initState();
    final app = widget.application;
    _selectedPersonId = app.applicantId.isNotEmpty ? app.applicantId : null;
    _nameController = TextEditingController(text: app.applicantName);
    _phoneController = TextEditingController(text: app.applicantPhone);
    _addressController = TextEditingController(text: app.applicantAddress ?? '');
    _mouzaController = TextEditingController(text: app.mouza ?? '');
    _appNumberController = TextEditingController(text: app.appNumber ?? '');
    _caseNumberController = TextEditingController(
      text: app.caseNumber != null && app.caseNumber!.trim().isNotEmpty
          ? CaseNumberFormatter.formatDisplay(app.caseNumber)
          : '',
    );
    _agreedAmountController =
        TextEditingController(text: app.agreedAmount.inTaka.toString());
    _useSamePhoneForPortal = app.portalPhone == null ||
        app.portalPhone!.trim().isEmpty ||
        app.portalPhone!.trim() == app.applicantPhone.trim();
    _portalPhoneController = TextEditingController(
      text: _useSamePhoneForPortal ? '' : (app.portalPhone ?? ''),
    );
    _portalPasswordController =
        TextEditingController(text: app.portalPassword ?? '');
    _notesController = TextEditingController(text: app.notes ?? '');
    _selectedWorkType = app.workType;
    _selectedOffice = app.officeName;
    _applicationDate = app.applicationDate;

    if (app.referencePersonName != null &&
        app.referencePersonName!.trim().isNotEmpty) {
      final liveRefs = ref.read(referencesStreamProvider).valueOrNull;
      final matchedRef = liveRefs
          ?.where((r) =>
              (app.referencePersonId != null &&
                  r.id == app.referencePersonId) ||
              r.name == app.referencePersonName)
          .firstOrNull;
      _selectedReference = matchedRef != null
          ? DemoReference(
              id: matchedRef.id,
              name: matchedRef.name,
              phone: matchedRef.phone,
              address: matchedRef.address,
              photo: matchedRef.photo,
              notes: matchedRef.notes,
            )
          : DemoReference(
              id: app.referencePersonId ?? '',
              name: app.referencePersonName!,
              phone: '',
            );
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _mouzaController.dispose();
    _appNumberController.dispose();
    _caseNumberController.dispose();
    _agreedAmountController.dispose();
    _portalPhoneController.dispose();
    _portalPasswordController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _selectDate() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showDatePicker(
      context: context,
      initialDate: _applicationDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null && mounted) {
      setState(() => _applicationDate = picked);
    }
  }

  void _showAddWorkTypeDialog() {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('নতুন কাজের ধরন যোগ করুন'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            label: AppFieldLabel.inline(label: 'কাজের নাম', isRequired: true),
            hintText: 'যেমন: মিস কেস বা নামজারি আপিল',
          ),
        ),
        actionsPadding:
            const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.lg),
        actions: [
          AppDialogActionRow(
            confirmText: 'যোগ করুন',
            onConfirm: () {
              final newType = controller.text.trim();
              if (newType.isNotEmpty) {
                ref
                    .read(categoryControllerProvider.notifier)
                    .createWorkType(name: newType);
                setState(() {
                  _selectedWorkType = newType;
                });
                Navigator.pop(ctx);
              }
            },
          ),
        ],
      ),
    );
  }

  void _showPersonSelector() async {
    FocusManager.instance.primaryFocus?.unfocus();
    String searchQuery = '';
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Consumer(
        builder: (ctx, modalRef, _) {
          final livePersons = modalRef.watch(personsStreamProvider).valueOrNull;
          return StatefulBuilder(
            builder: (context, setModalState) {
              final personList = livePersons != null
              ? livePersons
                  .map((p) => DemoPerson(
                        id: p.id,
                        name: p.name,
                        phone: p.phone,
                        address: p.address,
                        totalAgreed: Money.zero,
                        totalDue: Money.zero,
                      ))
                  .toList()
              : const <DemoPerson>[];

          final filteredPersons = personList.where((p) {
            if (searchQuery.isEmpty) return true;
            final query = searchQuery.toLowerCase();
            return p.name.toLowerCase().contains(query) ||
                p.phone.contains(query) ||
                BengaliDigits.toBengali(p.phone).contains(query);
          }).toList();

          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom,
              top: AppSpacing.md,
              left: AppSpacing.base,
              right: AppSpacing.base,
            ),
            child: SizedBox(
              height: MediaQuery.of(context).size.height * 0.65,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.slate300,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'সংরক্ষিত গ্রাহক নির্বাচন',
                        style: AppTypography.headingSmall
                            .copyWith(fontWeight: FontWeight.w700),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close,
                            size: 20, color: AppColors.slate500),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'গ্রাহক নির্বাচন করলে নাম, মোবাইল ও ঠিকানা স্বয়ংক্রিয় পূরণ হবে',
                    style: AppTypography.bodySmall
                        .copyWith(color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    decoration: InputDecoration(
                      hintText: 'নাম বা মোবাইল নম্বর দিয়ে খুঁজুন...',
                      prefixIcon: const Icon(Icons.search,
                          size: 20, color: AppColors.slate400),
                      filled: true,
                      fillColor: AppColors.slate50,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusMd),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusMd),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                    ),
                    onChanged: (val) {
                      setModalState(() {
                        searchQuery = val.trim();
                      });
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Expanded(
                    child: filteredPersons.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.person_off_outlined,
                                    size: 40, color: AppColors.slate300),
                                const SizedBox(height: AppSpacing.sm),
                                Text(
                                  'কোনো গ্রাহক পাওয়া যায়নি',
                                  style: AppTypography.bodyMedium
                                      .copyWith(color: AppColors.textMuted),
                                ),
                              ],
                            ),
                          )
                        : ListView.separated(
                            itemCount: filteredPersons.length,
                            separatorBuilder: (c, i) =>
                                const Divider(height: 1),
                            itemBuilder: (c, i) {
                              final p = filteredPersons[i];
                              final isCurrent = _selectedPersonId == p.id;
                              return ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                    vertical: 4, horizontal: 4),
                                leading: CircleAvatar(
                                  backgroundColor: isCurrent
                                      ? AppColors.primary
                                      : AppColors.primarySurface,
                                  child: Text(
                                    p.name.isNotEmpty
                                        ? p.name.characters.first
                                        : '?',
                                    style: TextStyle(
                                      color: isCurrent
                                          ? Colors.white
                                          : AppColors.primary,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                title: Text(
                                  p.name,
                                  style: AppTypography.titleMedium.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: isCurrent
                                        ? AppColors.primary
                                        : AppColors.textPrimary,
                                  ),
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      BengaliDigits.toBengali(p.phone),
                                      style: AppTypography.bodySmall.copyWith(
                                          color: AppColors.textSecondary),
                                    ),
                                    if (p.address != null &&
                                        p.address!.isNotEmpty)
                                      Text(
                                        p.address!,
                                        style: AppTypography.bodySmall.copyWith(
                                          color: AppColors.slate400,
                                          fontSize: 11.5,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                  ],
                                ),
                                trailing: isCurrent
                                    ? const Icon(Icons.check_circle,
                                        size: 20, color: AppColors.primary)
                                    : const Icon(Icons.arrow_forward_ios,
                                        size: 14, color: AppColors.slate400),
                                onTap: () {
                                  FocusScope.of(ctx).unfocus();
                                  FocusManager.instance.primaryFocus?.unfocus();
                                  setState(() {
                                    _selectedPersonId = p.id;
                                    _nameController.text = p.name;
                                    _phoneController.text = p.phone;
                                    _addressController.text = p.address ?? '';
                                  });
                                  Navigator.pop(ctx);
                                },
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
            },
          );
        },
      ),
    );

    if (mounted) {
      FocusScope.of(context).unfocus();
      FocusManager.instance.primaryFocus?.unfocus();
    }
  }

  Future<void> _saveChanges() async {
    FocusManager.instance.primaryFocus?.unfocus();

    final rawCase = _caseNumberController.text.trim();
    if (rawCase.isNotEmpty) {
      final formattedCase = CaseNumberFormatter.format(
        rawCase,
        referenceDate: _applicationDate,
      );
      if (formattedCase != null && formattedCase != _caseNumberController.text) {
        _caseNumberController.text = formattedCase;
      }
    }

    if (!_formKey.currentState!.validate()) return;

    if (_selectedWorkType.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('কাজের ধরন নির্বাচন আবশ্যক'),
          backgroundColor: AppColors.rose,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (_selectedOffice.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('ভূমি অফিস নির্বাচন আবশ্যক'),
          backgroundColor: AppColors.rose,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final agreedTaka = int.tryParse(BengaliDigits.toEnglish(
            _agreedAmountController.text.replaceAll(',', ''))) ??
        widget.application.agreedAmount.inTaka;
    final agreedPaisa = Money.fromTaka(agreedTaka).paisa;

    final rawPortalPhone = _portalPhoneController.text.trim();
    final portalPhoneToSave = _useSamePhoneForPortal
        ? ''
        : (rawPortalPhone.isNotEmpty
            ? AppValidators.standardizePhone(rawPortalPhone)
            : '');
    final portalPasswordToSave = _portalPasswordController.text.trim();

    final cleanCaseAfter = _caseNumberController.text.trim();
    final formattedCaseToSave = cleanCaseAfter.isNotEmpty
        ? (CaseNumberFormatter.format(
              cleanCaseAfter,
              referenceDate: _applicationDate,
            ) ??
            cleanCaseAfter)
        : '';

    final hasRef = _selectedReference != null &&
        _selectedReference!.name.trim().isNotEmpty;

    try {
      await ref.read(applicationControllerProvider.notifier).updateApplication(
            id: widget.application.id,
            applicantId: _selectedPersonId,
            applicantName: _nameController.text.trim(),
            applicantPhone:
                AppValidators.standardizePhone(_phoneController.text.trim()),
            applicantAddress: _addressController.text.trim(),
            referenceId: hasRef && _selectedReference!.id.isNotEmpty
                ? _selectedReference!.id
                : null,
            referenceName: hasRef ? _selectedReference!.name.trim() : null,
            clearReference: !hasRef,
            officeName: _selectedOffice.trim(),
            mouza: _mouzaController.text.trim(),
            appNumber: _appNumberController.text.trim(),
            caseNumber: formattedCaseToSave,
            workType: _selectedWorkType.trim(),
            applicationDate: _applicationDate,
            agreedAmountPaisa: agreedPaisa,
            portalPhone: portalPhoneToSave,
            portalPassword: portalPasswordToSave,
            updatePortalCredentials: true,
            notes: _notesController.text.trim(),
          );

      if (!mounted) return;

      final mutationState = ref.read(applicationControllerProvider);
      if (mutationState.hasError) {
        final err = mutationState.error;
        final msg = err is AppFailure
            ? err.message
            : 'হালনাগাদে একটি সমস্যা হয়েছে। অনুগ্রহ করে আবার চেষ্টা করুন।';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg),
            backgroundColor: AppColors.rose,
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('আবেদনের তথ্য সফলভাবে হালনাগাদ করা হয়েছে।'),
          backgroundColor: AppColors.emerald,
        ),
      );

      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString()),
          backgroundColor: AppColors.rose,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSaving = ref.watch(applicationControllerProvider).isLoading;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('আবেদন তথ্য সম্পাদনা'),
      ),
      body: GestureDetector(
        onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
        behavior: HitTestBehavior.translucent,
        child: ResponsiveContainer(
          maxWidth: 850,
          child: Form(
            key: _formKey,
            child: ListView(
              padding: EdgeInsets.all(
                context.isWide ? AppSpacing.xl : AppSpacing.base,
              ),
              children: [
                _buildEditCard(
                  title: 'আবেদনকারীর তথ্য',
                  trailing: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: _showPersonSelector,
                      borderRadius:
                          BorderRadius.circular(AppSpacing.radiusPill),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: AppColors.primarySurface,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusPill),
                          border: Border.all(color: AppColors.primaryLight),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.person_search_outlined,
                                size: 14, color: AppColors.primary),
                            const SizedBox(width: 4),
                            Text(
                              'সংরক্ষিত গ্রাহক',
                              style: AppTypography.labelMedium.copyWith(
                                color: AppColors.primary,
                                fontWeight: FontWeight.w600,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  children: [
                    AppTextField(
                      label: 'আবেদনকারীর নাম',
                      hint: 'যেমন: মো: রহিম উদ্দিন',
                      controller: _nameController,
                      isRequired: true,
                      prefixIcon: const Icon(Icons.person_outline,
                          size: 18, color: AppColors.slate400),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) {
                          return 'আবেদনকারীর নাম আবশ্যক';
                        }
                        if (v.trim().length < 2) {
                          return 'সঠিক নাম লিখুন (কমপক্ষে ২ অক্ষর)';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppTextField(
                      label: 'মোবাইল নম্বর',
                      hint: '০১৭১১২২৩৩৪৪',
                      controller: _phoneController,
                      isRequired: true,
                      keyboardType: TextInputType.phone,
                      inputFormatters: [BdPhoneInputFormatter()],
                      prefixIcon: const Icon(Icons.phone_android_outlined,
                          size: 18, color: AppColors.slate400),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) {
                          return 'মোবাইল নম্বর আবশ্যক';
                        }
                        if (!AppValidators.isValidPhone(v)) {
                          return 'সঠিক ১১ ডিজিটের মোবাইল নম্বর দিন (যেমন: ০১৭১১২২৩৩৪৪)';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppTextField(
                      label: 'ঠিকানা',
                      hint: 'গ্রাম, ডাকঘর, উপজেলা, জেলা...',
                      controller: _addressController,
                      isRequired: false,
                      maxLines: 2,
                      prefixIcon: const Icon(Icons.home_outlined,
                          size: 18, color: AppColors.slate400),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.base),
                _buildEditCard(
                  title: 'কাজের তথ্য',
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const AppFieldLabel(
                          label: 'কাজের ধরন',
                          isRequired: true,
                        ),
                        InkWell(
                          onTap: _showAddWorkTypeDialog,
                          child: Text(
                            '+ নতুন ধরন',
                            style: AppTypography.labelMedium
                                .copyWith(color: AppColors.primary),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs + 2),
                    Builder(
                      builder: (context) {
                        final liveWorkTypes = ref
                            .watch(workTypesStreamProvider)
                            .valueOrNull
                            ?.map((w) => w.name)
                            .toList();
                        final baseTypes =
                            (liveWorkTypes != null && liveWorkTypes.isNotEmpty)
                                ? liveWorkTypes
                                : DemoStore.workTypes;
                        // সফট ডিলিট করা পুরনো কাজের ধরনও সম্পাদনার সময় নির্বাচনযোগ্য রাখুন
                        final types = (_selectedWorkType.isNotEmpty &&
                                !baseTypes.contains(_selectedWorkType))
                            ? [...baseTypes, _selectedWorkType]
                            : baseTypes;

                        return Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: types.map((wt) {
                            final isSel = _selectedWorkType == wt;
                            return ChoiceChip(
                              label: Text(wt),
                              selected: isSel,
                              onSelected: (sel) {
                                if (sel) setState(() => _selectedWorkType = wt);
                              },
                              selectedColor: AppColors.primarySurface,
                              backgroundColor: AppColors.slate100,
                              labelStyle: TextStyle(
                                color: isSel
                                    ? AppColors.primary
                                    : AppColors.textSecondary,
                                fontWeight: isSel
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                fontFamily: AppTypography.fontFamily,
                              ),
                              side: BorderSide(
                                  color: isSel
                                      ? AppColors.primary
                                      : AppColors.border),
                            );
                          }).toList(),
                        );
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                    OfficeMouzaSelector(
                      selectedOffice: _selectedOffice,
                      onOfficeChanged: (val) {
                        setState(() => _selectedOffice = val);
                      },
                      mouzaController: _mouzaController,
                      isRequiredOffice: true,
                      isRequiredMouza: false,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const AppFieldLabel(
                          label: 'আবেদনের তারিখ',
                          isRequired: true,
                        ),
                        const SizedBox(height: AppSpacing.xs + 2),
                        InkWell(
                          onTap: _selectDate,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusMd),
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
                                    size: 16, color: AppColors.primary),
                                const SizedBox(width: AppSpacing.sm),
                                Text(
                                  BengaliDigits.toBengali(
                                    '${_applicationDate.day}/${_applicationDate.month}/${_applicationDate.year}',
                                  ),
                                  style: AppTypography.bodyMedium
                                      .copyWith(fontWeight: FontWeight.w600),
                                ),
                                const Spacer(),
                                const Icon(Icons.edit_calendar,
                                    size: 16, color: AppColors.slate400),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppTextField(
                      label: 'আবেদন নম্বর',
                      hint: 'SAV-MUT-২০২৬...',
                      controller: _appNumberController,
                      prefixIcon: const Icon(Icons.tag,
                          size: 18, color: AppColors.slate400),
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) return null;
                        if (val.trim().length < 3) {
                          return 'সঠিক আবেদন নম্বর দিন';
                        }
                        final allApps = ref
                                .read(applicationsWithFinancialsStreamProvider)
                                .valueOrNull ??
                            const [];
                        final isDuplicate = allApps.any(
                          (a) =>
                              a.application.id != widget.application.id &&
                              a.application.appNumber != null &&
                              a.application.appNumber!.trim().toLowerCase() ==
                                  val.trim().toLowerCase(),
                        );
                        if (isDuplicate) {
                          return 'নম্বরটি ইতিমধ্যে ব্যবহৃত';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                    CaseNumberField(
                      controller: _caseNumberController,
                      referenceDate: _applicationDate,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.base),
                _buildEditCard(
                  title: 'ভূমি পোর্টাল লগইন তথ্য (LSG)',
                  children: [
                    CheckboxListTile(
                      value: _useSamePhoneForPortal,
                      onChanged: (val) {
                        setState(() => _useSamePhoneForPortal = val ?? true);
                      },
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      controlAffinity: ListTileControlAffinity.leading,
                      activeColor: AppColors.primary,
                      title: Text(
                        'আবেদনকারীর মোবাইল নম্বরই পোর্টাল লগইন নম্বর',
                        style: AppTypography.bodyMedium.copyWith(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    if (!_useSamePhoneForPortal) ...[
                      const SizedBox(height: AppSpacing.sm),
                      AppTextField(
                        label: 'পোর্টাল লগইন মোবাইল নম্বর',
                        hint: 'আবেদনে ব্যবহৃত আলাদা মোবাইল নম্বর',
                        controller: _portalPhoneController,
                        keyboardType: TextInputType.phone,
                        inputFormatters: [BdPhoneInputFormatter()],
                        prefixIcon: const Icon(Icons.sim_card_outlined,
                            size: 18, color: AppColors.slate400),
                        validator: (val) {
                          if (_useSamePhoneForPortal ||
                              val == null ||
                              val.trim().isEmpty) {
                            return null;
                          }
                          if (!AppValidators.isValidPhone(val)) {
                            return 'সঠিক ১১ ডিজিটের মোবাইল নম্বর দিন';
                          }
                          return null;
                        },
                      ),
                    ],
                    const SizedBox(height: AppSpacing.md),
                    AppTextField(
                      label: 'পোর্টাল পাসওয়ার্ড',
                      hint: 'ডিফল্ট: ${LandPortalHelper.defaultPortalPassword}',
                      controller: _portalPasswordController,
                      obscureText: _obscurePortalPassword,
                      prefixIcon: const Icon(Icons.lock_outline_rounded,
                          size: 18, color: AppColors.slate400),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscurePortalPassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          size: 18,
                          color: AppColors.slate500,
                        ),
                        onPressed: () {
                          setState(() =>
                              _obscurePortalPassword = !_obscurePortalPassword);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.base),
                _buildEditCard(
                  title: 'রেফারেন্স, আর্থিক চুক্তি ও নোট',
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const AppFieldLabel(
                          label: 'রেফারেন্স ব্যক্তি',
                          isRequired: false,
                        ),
                        const SizedBox(height: AppSpacing.xs + 2),
                        InkWell(
                          onTap: () async {
                            FocusManager.instance.primaryFocus?.unfocus();
                            final selected = await ReferenceSelectorSheet.show(
                              context,
                              initialReference: _selectedReference,
                            );
                            if (mounted) {
                              FocusManager.instance.primaryFocus?.unfocus();
                              setState(() => _selectedReference = selected);
                            }
                          },
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusMd),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius:
                                  BorderRadius.circular(AppSpacing.radiusMd),
                              border: Border.all(
                                color: _selectedReference != null
                                    ? AppColors.primary
                                    : AppColors.border,
                                width: _selectedReference != null ? 1.5 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.handshake_outlined,
                                  size: 20,
                                  color: _selectedReference != null
                                      ? AppColors.primary
                                      : AppColors.slate400,
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: _selectedReference != null
                                      ? Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              _selectedReference!.name,
                                              style: AppTypography.bodyMedium
                                                  .copyWith(
                                                fontWeight: FontWeight.w700,
                                                color: AppColors.primary,
                                              ),
                                            ),
                                            if (_selectedReference!
                                                .phone.isNotEmpty)
                                              Text(
                                                BengaliDigits.toBengali(
                                                    _selectedReference!.phone),
                                                style: AppTypography.bodySmall
                                                    .copyWith(
                                                  color:
                                                      AppColors.textSecondary,
                                                  fontSize: 11.5,
                                                ),
                                              ),
                                          ],
                                        )
                                      : Text(
                                          'রেফারেন্স ব্যক্তি নির্বাচন করুন (যদি থাকে)',
                                          style: AppTypography.bodyMedium
                                              .copyWith(
                                            color: AppColors.textMuted,
                                          ),
                                        ),
                                ),
                                if (_selectedReference != null)
                                  IconButton(
                                    icon: const Icon(Icons.clear,
                                        size: 18, color: AppColors.rose),
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                    onPressed: () {
                                      setState(
                                          () => _selectedReference = null);
                                    },
                                  )
                                else
                                  const Icon(Icons.arrow_drop_down,
                                      color: AppColors.slate400),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    MoneyField(
                      label: 'চুক্তিকৃত মোট টাকা',
                      controller: _agreedAmountController,
                      isRequired: true,
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) {
                          return 'চুক্তির সার্ভিস ফি উল্লেখ করুন';
                        }
                        final fee = int.tryParse(BengaliDigits.toEnglish(
                            val.replaceAll(',', '').trim()));
                        if (fee == null || fee <= 0) {
                          return 'চুক্তির সার্ভিস ফি উল্লেখ করুন';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppTextField(
                      label: 'বিশেষ নোট',
                      hint: 'কোনো বিশেষ নির্দেশনা থাকলে লিখে রাখুন...',
                      controller: _notesController,
                      maxLines: 2,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xl),
                AppButton(
                  text: 'পরিবর্তন সংরক্ষণ করুন',
                  icon: Icons.check,
                  isLoading: isSaving,
                  onPressed: _saveChanges,
                ),
                const SizedBox(height: AppSpacing.xl),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEditCard({
    required String title,
    Widget? trailing,
    required List<Widget> children,
  }) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.base),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: AppTypography.headingSmall.copyWith(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (trailing != null) trailing,
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          const Divider(),
          const SizedBox(height: AppSpacing.md),
          ...children,
        ],
      ),
    );
  }
}

