import 'package:bhumi_kajer_hisab/core/database/app_database.dart';
import 'package:bhumi_kajer_hisab/core/database/database_provider.dart';
import 'package:bhumi_kajer_hisab/core/demo/demo_data.dart';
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
  group('Payment Edit (জমার তথ্য সম্পাদনা) — Repository & Ledger Rules', () {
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

    test('ভুল এন্ট্রি (৮০০ টাকা) সংশোধন করে ৫০০ টাকা করলে অডিট ট্রেইল ও বকেয়া সঠিকভাবে হালনাগাদ হয়', () async {
      final office = await officeRepo.createOffice(name: 'সাভার ভূমি অফিস');
      final app = await appRepo.createApplication(
        applicantName: 'আবুল কালাম',
        applicantPhone: '01711223344',
        officeId: office.id,
        officeName: office.name,
        workType: 'নামজারি',
        agreedAmountPaisa: 100000, // ৳১,০০০ চুক্তি
      );

      // ভুল করে ৳৮০০ এন্ট্রি দেওয়া হলো
      final wrongPayment = await financeRepo.addPayment(
        applicationId: app.id,
        amountPaisa: 80000,
        method: 'নগদ',
        note: 'প্রথম কিস্তি',
      );

      var financials = await financeRepo.getApplicationFinancials(app.id);
      expect(financials.receivedPaisa, 80000);
      expect(financials.effectiveDue.paisa, 20000);

      // ভুল সংশোধন করে ৳৫০০ (বিকাশ) করা হলো
      final correctedDate = DateTime(2026, 12, 10);
      final updatedPayment = await financeRepo.updatePayment(
        id: wrongPayment.id,
        amountPaisa: 50000,
        date: correctedDate,
        method: 'বিকাশ',
        note: 'সংশোধিত ৫০০ টাকা',
        allowOverpayment: false,
      );

      expect(updatedPayment.id, isNot(wrongPayment.id));
      expect(updatedPayment.amount, 50000);
      expect(updatedPayment.method, 'বিকাশ');
      expect(updatedPayment.note, 'সংশোধিত ৫০০ টাকা');
      expect(updatedPayment.date, correctedDate.millisecondsSinceEpoch);

      // পুরাতন রেকর্ড সফট ডিলিট হয়েছে এবং অ্যাক্টিভ তালিকায় কেবল নতুনটি আছে
      final activePayments = await financeRepo.getPaymentsForApplication(app.id);
      expect(activePayments.length, 1);
      expect(activePayments.first.id, updatedPayment.id);
      expect(activePayments.first.amount, 50000);

      final allRows = await db.select(db.payments).get();
      expect(allRows.length, 2);
      final oldRow = allRows.firstWhere((p) => p.id == wrongPayment.id);
      expect(oldRow.deletedAt, isNotNull);

      // আবেদনের বকেয়া ৳৫০০ হয়েছে
      financials = await financeRepo.getApplicationFinancials(app.id);
      expect(financials.receivedPaisa, 50000);
      expect(financials.effectiveDue.paisa, 50000);

      // ক্যাশবই ভিউতে কেবল সংশোধিত ৳৫০০ এন্ট্রি দেখাচ্ছে
      final txs = await financeRepo.getUnifiedTransactions();
      expect(txs.length, 1);
      expect(txs.first.amount, 50000);
      expect(txs.first.paymentMethod, 'বিকাশ');
    });

    test('অপরিবর্তিত অবস্থায় সংরক্ষণ করলে অপ্রয়োজনীয় ডুপ্লিকেট তৈরি হয় না', () async {
      final office = await officeRepo.createOffice(name: 'কেরানীগঞ্জ ভূমি অফিস');
      final app = await appRepo.createApplication(
        applicantName: 'রফিকুল',
        applicantPhone: '01811223344',
        officeId: office.id,
        officeName: office.name,
        workType: 'জমাভাগ',
        agreedAmountPaisa: 200000,
      );
      final payDate = DateTime(2026, 12, 5);
      final p = await financeRepo.addPayment(
        applicationId: app.id,
        amountPaisa: 50000,
        date: payDate,
        method: 'নগদ',
        note: 'অগ্রিম',
      );

      final result = await financeRepo.updatePayment(
        id: p.id,
        amountPaisa: 50000,
        date: payDate,
        method: 'নগদ',
        note: 'অগ্রিম',
      );

      expect(result.id, p.id);
      final allRows = await db.select(db.payments).get();
      expect(allRows.length, 1);
    });

    test('শূন্য বা ঋণাত্মক অংক দিলে AppFailure.invalidAmount ছুঁড়ে দেয়', () async {
      final office = await officeRepo.createOffice(name: 'সাভার ভূমি অফিস');
      final app = await appRepo.createApplication(
        applicantName: 'সেলিম',
        applicantPhone: '01911223344',
        officeId: office.id,
        officeName: office.name,
        workType: 'নামজারি',
        agreedAmountPaisa: 100000,
      );
      final p = await financeRepo.addPayment(
        applicationId: app.id,
        amountPaisa: 50000,
      );

      await expectLater(
        () => financeRepo.updatePayment(id: p.id, amountPaisa: 0),
        throwsA(isA<AppFailure>().having((f) => f.code, 'code', 'invalidAmount')),
      );
    });

    test('একাধিক কিস্তি, খরচ এবং ওভারপেমেন্টের পর এডিট করলে নিট ইনকাম ও ওভারভিউ একদম সঠিক থাকে', () async {
      final office = await officeRepo.createOffice(name: 'সাভার ভূমি অফিস');
      final app = await appRepo.createApplication(
        applicantName: 'মাসুদ রানা',
        applicantPhone: '01711223344',
        officeId: office.id,
        officeName: office.name,
        workType: 'নামজারি',
        agreedAmountPaisa: 200000, // ৳২,০০০ চুক্তি
        initialPaymentPaisa: 50000, // ৳৫০০ অগ্রিম
      );

      // দ্বিতীয় কিস্তিতে ভুল করে ৳৮০০ এন্ট্রি ও ৳২০০ কাজের খরচ
      final wrongSecond = await financeRepo.addPayment(
        applicationId: app.id,
        amountPaisa: 80000,
        method: 'বিকাশ',
      );
      await financeRepo.addApplicationExpense(
        applicationId: app.id,
        amountPaisa: 20000,
        category: 'সরকারি ফি',
      );

      var overview = await financeRepo.getShopFinancialOverview();
      expect(overview.totalApplicationReceived, 130000); // ৫০০ + ৮০০
      expect(overview.totalEffectiveDue, 70000); // ২০০০ - ১৩০০
      expect(overview.netRealizedIncome.paisa, 110000); // ১৩০০ - ২০০

      // ভুল ৮০০ সংশোধন করে ৪০০ করা হলো
      await financeRepo.updatePayment(
        id: wrongSecond.id,
        amountPaisa: 40000,
        method: 'বিকাশ',
      );

      final appFin = await financeRepo.getApplicationFinancials(app.id);
      expect(appFin.agreedPaisa, 200000);
      expect(appFin.receivedPaisa, 90000); // ৫০০ + ৪০০
      expect(appFin.expensePaisa, 20000);
      expect(appFin.actualIncome.paisa, 70000); // ৯০০ - ২০০
      expect(appFin.effectiveDue.paisa, 110000); // ২০০০ - ৯০০

      overview = await financeRepo.getShopFinancialOverview();
      expect(overview.totalApplicationReceived, 90000);
      expect(overview.totalEffectiveDue, 110000);
      expect(overview.netRealizedIncome.paisa, 70000);

      // চুক্তির টাকা এডিট করে ২,০০০ থেকে ১,৫০০ করা হলো
      await appRepo.updateApplication(id: app.id, agreedAmountPaisa: 150000);
      final afterContractEdit = await financeRepo.getApplicationFinancials(app.id);
      expect(afterContractEdit.agreedPaisa, 150000);
      expect(afterContractEdit.receivedPaisa, 90000);
      expect(afterContractEdit.effectiveDue.paisa, 60000); // ১৫০০ - ৯০০
    });

    test('DemoApplication বকেয়া কখনো ঋণাত্মক হয় না এবং অতিরিক্ত জমা আলাদা হিসেবে পাওয়া যায়', () {
      final app = DemoApplication(
        id: 'app-overpay',
        applicantId: 'p-1',
        applicantName: 'টেস্ট',
        applicantPhone: '01711000000',
        workType: 'নামজারি',
        officeName: 'সাভার',
        applicationDate: DateTime(2026, 12, 14),
        status: 'আবেদন',
        agreedAmount: Money.fromTaka(500),
        receivedAmount: Money.fromTaka(800),
        expenseAmount: Money.fromTaka(100),
      );

      expect(app.rawDueAmount, Money.zero);
      expect(app.dueAmount, Money.zero);
      expect(app.overpaidAmount, Money.fromTaka(300));
      expect(app.actualIncome, Money.fromTaka(700));
    });
  });

  group('Payment Edit UI Widget Tests', () {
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

    testWidgets('ApplicationDetailScreen-এ জমার কার্ডে Edit ও Delete বাটন থাকে এবং Edit করে ৮০০ থেকে ৫০০ টাকা করা যায়', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final office = await officeRepo.createOffice(name: 'সাভার ভূমি অফিস');
      final createdApp = await appRepo.createApplication(
        applicantName: 'মোঃ জামাল উদ্দিন',
        applicantPhone: '01711223344',
        officeId: office.id,
        officeName: office.name,
        workType: 'নামজারি',
        agreedAmountPaisa: 100000, // ৳১,০০০
      );

      final wrongPayment = await financeRepo.addPayment(
        applicationId: createdApp.id,
        amountPaisa: 80000, // ভুল এন্ট্রি ৳৮০০
        method: 'নগদ',
        note: 'ভুল এন্ট্রি',
      );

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

      expect(find.text('৳৮০০'), findsWidgets);
      final editBtn = find.byKey(Key('payment_edit_${wrongPayment.id}'));
      final deleteBtn = find.byKey(Key('payment_delete_${wrongPayment.id}'));
      expect(editBtn, findsOneWidget);
      expect(deleteBtn, findsOneWidget);

      // Edit বাটনে চাপ দিন
      await tester.ensureVisible(editBtn);
      await tester.tap(editBtn);
      await tester.pumpAndSettle();

      // PaymentFormScreen edit মোডে খুলেছে ও ৮০০ প্রি-ফিল্ড আছে
      expect(find.text('জমার তথ্য সম্পাদনা'), findsOneWidget);
      expect(find.text('800'), findsOneWidget);

      // পরিমাণ পরিবর্তন করে 500 লিখুন — সেভের আগেই লাইভ প্রিভিউতে সঠিক হিসাব দেখাবে
      await tester.enterText(find.byType(TextFormField).first, '500');
      await tester.pumpAndSettle();

      expect(find.text('সংশোধনের পর মোট জমা'), findsOneWidget);
      expect(find.text('নতুন বকেয়া'), findsOneWidget);
      expect(find.text('৳৫০০'), findsWidgets);

      final saveBtn = find.text('পরিবর্তন সংরক্ষণ করুন');
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      // এখন ডিটেইল স্ক্রিনে মোট আদায় ৳৫০০ ও বকেয়া ৳৫০০ দেখাবে
      final activePayments = await financeRepo.getPaymentsForApplication(createdApp.id);
      expect(activePayments.length, 1);
      expect(activePayments.first.amount, 50000);
      expect(find.text('৳৫০০'), findsWidgets);
      expect(find.text('৳৮০০'), findsNothing);

      // Drift stream query cleanup timer নিষ্পত্তি
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    });

    testWidgets('ApplicationDetailScreen-এ জমার কার্ডে Delete বাটনে চাপ দিলে কনফার্ম হয়ে জমা মুছে যায়', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final office = await officeRepo.createOffice(name: 'সাভার ভূমি অফিস');
      final createdApp = await appRepo.createApplication(
        applicantName: 'রহিম মিয়া',
        applicantPhone: '01711223344',
        officeId: office.id,
        officeName: office.name,
        workType: 'নামজারি',
        agreedAmountPaisa: 100000,
      );

      final wrongPayment = await financeRepo.addPayment(
        applicationId: createdApp.id,
        amountPaisa: 80000,
        method: 'নগদ',
      );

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

      await tester.tap(find.text('৩. টাকার হিসাব'));
      await tester.pumpAndSettle();

      final deleteBtn = find.byKey(Key('payment_delete_${wrongPayment.id}'));
      await tester.ensureVisible(deleteBtn);
      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();

      expect(find.text('জমার রেকর্ড মুছে ফেলবেন?'), findsOneWidget);
      await tester.tap(find.text('হ্যাঁ, মুছুন'));
      await tester.pumpAndSettle();

      final activePayments = await financeRepo.getPaymentsForApplication(createdApp.id);
      expect(activePayments, isEmpty);
      expect(find.text('কোনো জমার রেকর্ড নেই'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    });

    testWidgets('TransactionHistoryScreen-এ আবেদন জমার লেনদেনে সম্পাদনা ও মুছুন অপশন দেখায়', (tester) async {
      final nowMs = DateTime(2026, 12, 14).millisecondsSinceEpoch;
      final txs = [
        UnifiedTransactionsViewData(
          id: 'pay-edit-1',
          type: 'income',
          source: 'applicationPayment',
          amount: 80000,
          date: nowMs,
          category: 'আবেদন কিস্তি জমা',
          applicationId: 'app-1',
          applicantName: 'করিম',
          paymentMethod: 'নগদ',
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

      final editBtn = find.byKey(const Key('tx_payment_edit_pay-edit-1'));
      final deleteBtn = find.byKey(const Key('tx_payment_delete_pay-edit-1'));
      expect(editBtn, findsOneWidget);
      expect(deleteBtn, findsOneWidget);

      await tester.tap(editBtn);
      await tester.pumpAndSettle();

      expect(find.text('জমার তথ্য সম্পাদনা'), findsOneWidget);
      expect(find.text('800'), findsOneWidget);
      expect(find.text('পরিবর্তন সংরক্ষণ করুন'), findsOneWidget);
    });
  });
}
