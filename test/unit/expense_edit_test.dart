import 'package:bhumi_kajer_hisab/core/database/app_database.dart';
import 'package:bhumi_kajer_hisab/core/database/database_provider.dart';
import 'package:bhumi_kajer_hisab/core/errors/app_failure.dart';
import 'package:bhumi_kajer_hisab/core/theme/app_theme.dart';
import 'package:bhumi_kajer_hisab/core/utils/money.dart';
import 'package:bhumi_kajer_hisab/features/applications/data/repositories/application_repository.dart';
import 'package:bhumi_kajer_hisab/features/applications/presentation/providers/application_providers.dart';
import 'package:bhumi_kajer_hisab/features/applications/presentation/screens/application_detail_screen.dart';
import 'package:bhumi_kajer_hisab/features/finance/data/repositories/finance_repository.dart';
import 'package:bhumi_kajer_hisab/features/finance/presentation/providers/finance_providers.dart';
import 'package:bhumi_kajer_hisab/features/finance/presentation/screens/transaction_history_screen.dart';
import 'package:bhumi_kajer_hisab/features/offices/data/repositories/office_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

AppDatabase _createInMemoryDb() {
  return AppDatabase(
    NativeDatabase.memory(
      setup: (db) {
        db.execute('PRAGMA foreign_keys = ON');
      },
    ),
  );
}

void main() {
  group('Expense Edit (খরচের পরিমাণ সম্পাদনা) — Repository & Calculation Rules', () {
    late AppDatabase db;
    late ApplicationRepository appRepo;
    late FinanceRepository financeRepo;
    late OfficeRepository officeRepo;

    setUp(() {
      db = _createInMemoryDb();
      appRepo = ApplicationRepository(db);
      financeRepo = FinanceRepository(db);
      officeRepo = OfficeRepository(db);
    });

    tearDown(() => db.close());

    test('একাধিক ধাপের খরচের মধ্য থেকে ভুল খরচ এডিট করলে স্ট্যাটাস লিংক, অডিট ট্রেইল ও সব হিসাব নির্ভুলভাবে হালনাগাদ হয়', () async {
      final office = await officeRepo.createOffice(name: 'ইউনিয়ন ভূমি অফিস, বালিয়াডাঙ্গা');
      final app = await appRepo.createApplication(
        applicantName: 'রজব',
        applicantPhone: '01711223344',
        officeId: office.id,
        officeName: office.name,
        workType: 'নামজারি',
        agreedAmountPaisa: 600000, // ৳৬,০০০
        initialPaymentPaisa: 200000, // ৳২,০০০ জমা
      );

      // ১ম ধাপ: প্রস্তাব প্রেরণ - ৳১,০০০
      await appRepo.transitionStatus(
        applicationId: app.id,
        newStatus: 'প্রস্তাব প্রেরণ',
        feeExpensePaisa: 100000,
        feeExpenseCategory: 'কাজের খরচ',
      );

      // ২য় ধাপ: মঞ্জুর - ভুল করে ৳১,৭০০ (170000 পয়সা)
      await appRepo.transitionStatus(
        applicationId: app.id,
        newStatus: 'মঞ্জুর',
        feeExpensePaisa: 170000,
        feeExpenseCategory: 'কাজের খরচ',
        note: 'মঞ্জুর ধাপের ফি',
      );

      final beforeExpenses = await financeRepo.getExpensesForApplication(app.id);
      expect(beforeExpenses.length, 2);
      final wrongExpense = beforeExpenses.firstWhere((e) => e.statusName == 'মঞ্জুর');

      // শুরুতে মোট খরচ ৳২,৭০০ ও প্রকৃত আয় -৳৭০০
      var financials = await financeRepo.getApplicationFinancials(app.id);
      expect(financials.expensePaisa, 270000);
      expect(financials.actualIncome.paisa, -70000);

      // ভুল ৳১,৭০০ সংশোধন করে ৳১,০০০ করা হলো (শুধু amount পরিবর্তন)
      final updatedExpense = await financeRepo.updateExpense(
        id: wrongExpense.id,
        amountPaisa: 100000,
        category: wrongExpense.category,
        date: DateTime.fromMillisecondsSinceEpoch(wrongExpense.date),
        note: wrongExpense.note,
      );

      expect(updatedExpense.id, isNot(wrongExpense.id));
      expect(updatedExpense.amount, 100000);
      expect(updatedExpense.category, 'কাজের খরচ');
      expect(updatedExpense.note, 'মঞ্জুর ধাপের ফি');
      expect(updatedExpense.statusName, 'মঞ্জুর');
      expect(updatedExpense.isStatusExp, 1);
      expect(updatedExpense.statusHistoryId, wrongExpense.statusHistoryId);

      // পুরাতন এন্ট্রি সফট-ডিলিট হয়েছে এবং অ্যাক্টিভ লিস্টে ২টিই আছে
      final activeExpenses = await financeRepo.getExpensesForApplication(app.id);
      expect(activeExpenses.length, 2);
      final allRows = await db.select(db.expenses).get();
      expect(allRows.length, 3);
      expect(allRows.firstWhere((e) => e.id == wrongExpense.id).deletedAt, isNotNull);

      // ApplicationWithFinancials, ApplicationFinancials, ShopFinancialOverview ও UnifiedTransactions সব ঠিক আছে
      final withFin = await appRepo.getApplicationWithFinancials(app.id);
      expect(withFin!.totalExpensePaisa, 200000); // ১০০০ + ১০০০
      expect(withFin.actualIncome.paisa, 0); // ২০০০ - ২০০০
      expect(withFin.estimatedIncome.paisa, 400000); // ৬০০০ - ২০০০

      financials = await financeRepo.getApplicationFinancials(app.id);
      expect(financials.expensePaisa, 200000);
      expect(financials.actualIncome.paisa, 0);
      expect(financials.estimatedIncome.paisa, 400000);

      final overview = await financeRepo.getShopFinancialOverview();
      expect(overview.totalApplicationReceived, 200000);
      expect(overview.totalApplicationExpense, 200000);
      expect(overview.totalCashExpense, Money.fromTaka(2000));
      expect(overview.netRealizedIncome, Money.zero);

      final txs = await financeRepo.getUnifiedTransactions();
      final expTxs = txs.where((t) => t.type == 'expense').toList();
      expect(expTxs.length, 2);
      expect(expTxs.fold<int>(0, (s, t) => s + t.amount), 200000);
      expect(expTxs.where((t) => t.statusName == 'মঞ্জুর').single.amount, 100000);
    });

    test('অপরিবর্তিত অবস্থায় খরচ আপডেট করলে অপ্রয়োজনীয় ডুপ্লিকেট তৈরি হয় না', () async {
      final office = await officeRepo.createOffice(name: 'সাভার ভূমি অফিস');
      final app = await appRepo.createApplication(
        applicantName: 'করিম',
        applicantPhone: '01811223344',
        officeId: office.id,
        officeName: office.name,
        workType: 'নামজারি',
        agreedAmountPaisa: 200000,
      );
      final expDate = DateTime(2026, 12, 5);
      final exp = await financeRepo.addApplicationExpense(
        applicationId: app.id,
        amountPaisa: 50000,
        category: 'সরকারি ফি',
        date: expDate,
        note: 'ফি',
      );

      final res = await financeRepo.updateExpense(
        id: exp.id,
        amountPaisa: 50000,
        category: 'সরকারি ফি',
        date: expDate,
        note: 'ফি',
      );

      expect(res.id, exp.id);
      final allRows = await db.select(db.expenses).get();
      expect(allRows.length, 1);
    });

    test('শূন্য বা ঋণাত্মক খরচ দিলে AppFailure.invalidAmount ছুঁড়ে দেয়', () async {
      final office = await officeRepo.createOffice(name: 'সাভার ভূমি অফিস');
      final app = await appRepo.createApplication(
        applicantName: 'সেলিম',
        applicantPhone: '01911223344',
        officeId: office.id,
        officeName: office.name,
        workType: 'নামজারি',
        agreedAmountPaisa: 100000,
      );
      final exp = await financeRepo.addApplicationExpense(
        applicationId: app.id,
        amountPaisa: 50000,
        category: 'সরকারি ফি',
      );

      await expectLater(
        () => financeRepo.updateExpense(
          id: exp.id,
          amountPaisa: 0,
          category: 'সরকারি ফি',
        ),
        throwsA(isA<AppFailure>().having((f) => f.code, 'code', 'invalidAmount')),
      );
    });
  });

  group('Expense Status Display & Amount-Only Edit UI Tests', () {
    late AppDatabase db;
    late ApplicationRepository appRepo;
    late FinanceRepository financeRepo;
    late OfficeRepository officeRepo;

    setUp(() {
      db = _createInMemoryDb();
      appRepo = ApplicationRepository(db);
      financeRepo = FinanceRepository(db);
      officeRepo = OfficeRepository(db);
    });

    tearDown(() => db.close());

    testWidgets(
        'ApplicationDetailScreen-এ খরচের কার্ডে শুধু Edit বাটন থাকে (Delete নয়), স্ট্যাটাস দেখায় এবং শুধু পরিমাণ Edit করলে সব হিসাব ঠিক হয়ে যায়',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final office = await officeRepo.createOffice(name: 'ইউনিয়ন ভূমি অফিস, বালিয়াডাঙ্গা');
      final createdApp = await appRepo.createApplication(
        applicantName: 'রজব',
        applicantPhone: '01711223344',
        officeId: office.id,
        officeName: office.name,
        workType: 'নামজারি',
        agreedAmountPaisa: 600000, // ৳৬,০০০
        initialPaymentPaisa: 200000, // ৳২,০০০ আদায়
      );

      // ধাপ ১: প্রস্তাব প্রেরণ (৳১,০০০)
      await appRepo.transitionStatus(
        applicationId: createdApp.id,
        newStatus: 'প্রস্তাব প্রেরণ',
        feeExpensePaisa: 100000,
        feeExpenseCategory: 'কাজের খরচ',
      );

      // ধাপ ২: মঞ্জুর (ভুল করে ৳১,৭০০)
      await appRepo.transitionStatus(
        applicationId: createdApp.id,
        newStatus: 'মঞ্জুর',
        feeExpensePaisa: 170000,
        feeExpenseCategory: 'কাজের খরচ',
      );

      final expenses = await financeRepo.getExpensesForApplication(createdApp.id);
      expect(expenses.length, 2);
      final wrongExpense = expenses.firstWhere((e) => e.statusName == 'মঞ্জুর');

      final withFin = await appRepo.getApplicationWithFinancials(createdApp.id);
      final demoApp = withFin!.toDemoApplication();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: ApplicationDetailScreen(application: demoApp),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // ৩. টাকার হিসাব ট্যাবে যান
      await tester.tap(find.text('৩. টাকার হিসাব'));
      await tester.pumpAndSettle();

      // শুরুতে মোট খরচ ৳২,৭০০ এবং প্রকৃত ইনকাম -৳৭০০
      expect(find.text('-৳৭০০'), findsOneWidget);
      expect(find.text('৳২,৭০০'), findsOneWidget);
      expect(find.text('আদায় ৳২,০০০ — কাজের খরচ ৳২,৭০০'), findsOneWidget);

      // স্ট্যাটাসের নাম ও পরিমাণ দেখাচ্ছে
      expect(find.text('৳১,৭০০'), findsOneWidget);
      expect(find.text('৳১,০০০'), findsOneWidget);
      expect(find.text('প্রস্তাব প্রেরণ'), findsWidgets);
      expect(find.text('মঞ্জুর'), findsWidgets);

      // শুধু Edit বাটন আছে, Delete বাটন নেই
      final editBtn = find.byKey(Key('expense_edit_${wrongExpense.id}'));
      expect(editBtn, findsOneWidget);
      expect(find.byKey(Key('expense_delete_${wrongExpense.id}')), findsNothing);

      // Edit বাটনে চাপ দিন -> শুধু পরিমাণ সম্পাদনার ডায়ালগ খুলবে
      await tester.ensureVisible(editBtn);
      await tester.tap(editBtn);
      await tester.pumpAndSettle();

      expect(find.text('খরচের পরিমাণ সম্পাদনা'), findsOneWidget);
      expect(find.text('স্ট্যাটাস: মঞ্জুর'), findsOneWidget);
      expect(find.text('1700'), findsOneWidget);

      // শূন্য লিখলে ভ্যালিডেশন মেসেজ দেখাবে
      await tester.enterText(find.widgetWithText(TextField, 'খরচের পরিমাণ'), '0');
      await tester.pumpAndSettle();
      await tester.tap(find.text('সংরক্ষণ করুন'));
      await tester.pumpAndSettle();
      expect(find.text('অনুগ্রহ করে শূন্যের বেশি সঠিক পরিমাণ লিখুন।'), findsOneWidget);

      // পরিমাণ পরিবর্তন করে 700 লিখুন -> সেভের আগেই লাইভ প্রিভিউতে মোট খরচ ৳১,৭০০ ও প্রকৃত ইনকাম ৳৩০০ দেখাবে
      await tester.enterText(find.widgetWithText(TextField, 'খরচের পরিমাণ'), '700');
      await tester.pumpAndSettle();

      expect(find.text('সংশোধনের পর মোট খরচ'), findsOneWidget);
      expect(find.text('নতুন প্রকৃত ইনকাম'), findsOneWidget);
      expect(find.text('৳৩০০'), findsWidgets);

      await tester.tap(find.text('সংরক্ষণ করুন'));
      await tester.pumpAndSettle();

      // সেভের পর সব হিসাব হালনাগাদ: মোট খরচ = ১০০০ + ৭০০ = ৳১,৭০০, প্রকৃত ইনকাম = ২০০০ - ১৭০০ = ৳৩০০
      expect(find.text('৳৩০০'), findsWidgets);
      expect(find.text('৳১,৭০০'), findsWidgets);
      expect(find.text('আদায় ৳২,০০০ — কাজের খরচ ৳১,৭০০'), findsOneWidget);
      expect(find.text('-৳৭০০'), findsNothing);
      expect(find.text('৳২,৭০০'), findsNothing);

      // ২. অগ্রগতি ট্যাবেও মঞ্জুর ধাপের খরচ ৳৭০০ দেখাচ্ছে
      await tester.tap(find.text('২. অগ্রগতি'));
      await tester.pumpAndSettle();
      expect(find.text('খরচ: ৳৭০০'), findsOneWidget);
      expect(find.text('খরচ: ৳১,০০০'), findsOneWidget);

      // ডাটাবেজে ওভারভিউ ও আবেদনের হিসাব যাচাই
      final overview = await financeRepo.getShopFinancialOverview();
      expect(overview.totalApplicationExpense, 170000);
      expect(overview.netRealizedIncome, Money.fromTaka(300));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    });

    testWidgets('TransactionHistoryScreen-এ স্ট্যাটাস খরচের লেনদেনে শুধু সম্পাদনা অপশন দেখায় (মুছুন নয়)', (tester) async {
      final nowMs = DateTime(2026, 12, 18).millisecondsSinceEpoch;
      final txs = [
        UnifiedTransactionsViewData(
          id: 'exp-edit-1',
          type: 'expense',
          source: 'statusExpense',
          amount: 170000,
          date: nowMs,
          category: 'কাজের খরচ',
          applicationId: 'app-1',
          applicantName: 'রজব',
          statusName: 'মঞ্জুর',
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            applicationsWithFinancialsStreamProvider.overrideWith((ref) => Stream.value([])),
            allUnifiedTransactionsStreamProvider.overrideWith((ref) => Stream.value(txs)),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const TransactionHistoryScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final editBtn = find.byKey(const Key('tx_expense_edit_exp-edit-1'));
      expect(editBtn, findsOneWidget);
      expect(find.byKey(const Key('tx_expense_delete_exp-edit-1')), findsNothing);

      await tester.tap(editBtn);
      await tester.pumpAndSettle();

      expect(find.text('খরচের তথ্য সম্পাদনা'), findsOneWidget);
      expect(find.text('খরচের ধাপ (স্ট্যাটাস): মঞ্জুর'), findsOneWidget);
      expect(find.text('1700'), findsOneWidget);
      // amountOnly হওয়ায় নতুন খাত বা তারিখ/নোট সম্পাদনা অপশন লুকানো থাকে
      expect(find.text('+ নতুন খাত'), findsNothing);
      expect(find.text('পরিবর্তন সংরক্ষণ করুন'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    });
  });
}
