import 'dart:io';

import 'package:bhumi_kajer_hisab/core/database/app_database.dart';
import 'package:bhumi_kajer_hisab/core/database/database_provider.dart';
import 'package:bhumi_kajer_hisab/features/applications/data/repositories/application_repository.dart';
import 'package:bhumi_kajer_hisab/features/applications/presentation/screens/application_detail_screen.dart';
import 'package:bhumi_kajer_hisab/features/finance/data/repositories/finance_repository.dart';
import 'package:bhumi_kajer_hisab/features/finance/presentation/screens/financial_overview_screen.dart';
import 'package:bhumi_kajer_hisab/features/finance/presentation/screens/transaction_history_screen.dart';
import 'package:bhumi_kajer_hisab/features/references/data/repositories/reference_repository.dart';
import 'package:bhumi_kajer_hisab/features/reports/presentation/screens/reports_screen.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

AppDatabase _createTestDb() {
  return AppDatabase(
    NativeDatabase.memory(
      setup: (db) {
        db.execute('PRAGMA foreign_keys = ON');
      },
    ),
  );
}

void main() {
  group('সম্পন্ন আবেদন ডিলিটের পর টাকার হিসাব সংরক্ষণ (Unit & Migration)', () {
    late AppDatabase db;
    late ApplicationRepository appRepo;
    late FinanceRepository finRepo;
    late ReferenceRepository refRepo;

    setUp(() {
      db = _createTestDb();
      appRepo = ApplicationRepository(db);
      finRepo = FinanceRepository(db);
      refRepo = ReferenceRepository(db);
    });

    tearDown(() async => db.close());

    test(
        'সম্পন্ন আবেদন ডিলিট হলেও ক্যাশবই ও আর্থিক ওভারভিউতে তার আয় ও ব্যয় থাকে, কিন্তু অসম্পূর্ণ ডিলিট আবেদনের হিসাব বাদ পড়ে',
        () async {
      final ref = await refRepo.createReference(
        name: 'হাজী করিম',
        phone: '01799887766',
      );

      // ১. একটি সম্পন্ন আবেদন তৈরি ও কিস্তি/ধাপ-ফি/খরচ লেনদেন
      final completedApp = await appRepo.createApplication(
        applicantName: 'সম্পন্ন গ্রাহক',
        applicantPhone: '01711111111',
        referenceId: ref.id,
        referenceName: ref.name,
        officeName: 'উপজেলা ভূমি অফিস, সাভার',
        workType: 'নামজারি',
        agreedAmountPaisa: 800000, // ৳৮,০০০
        initialPaymentPaisa: 300000, // ৳৩,০০০
      );

      await appRepo.transitionStatus(
        applicationId: completedApp.id,
        newStatus: 'সম্পন্ন',
        paymentReceivedPaisa: 500000, // ৳৫,০০০
        feeExpensePaisa: 110000, // ৳১,১০০
        feeExpenseCategory: 'ডিসিআর ফি',
      );

      await finRepo.addApplicationExpense(
        applicationId: completedApp.id,
        amountPaisa: 40000, // ৳৪০০
        category: 'যাতায়াত',
      );

      // ২. একাধিক অসম্পূর্ণ অবস্থার আবেদন তৈরি ও লেনদেন
      final incompleteApp1 = await appRepo.createApplication(
        applicantName: 'অসম্পূর্ণ গ্রাহক ১',
        applicantPhone: '01822222222',
        officeName: 'উপজেলা ভূমি অফিস, সাভার',
        workType: 'মিস কেস',
        agreedAmountPaisa: 600000, // ৳৬,০০০
        initialPaymentPaisa: 200000, // ৳২,০০০
      );
      await finRepo.addApplicationExpense(
        applicationId: incompleteApp1.id,
        amountPaisa: 50000, // ৳৫০০
        category: 'যাতায়াত',
      );

      final incompleteApp2 = await appRepo.createApplication(
        applicantName: 'অসম্পূর্ণ গ্রাহক ২',
        applicantPhone: '01933333333',
        officeName: 'উপজেলা ভূমি অফিস, সাভার',
        workType: 'খতিয়ান',
        agreedAmountPaisa: 500000,
        initialPaymentPaisa: 150000,
      );
      await appRepo.transitionStatus(
        applicationId: incompleteApp2.id,
        newStatus: 'শুনানি',
        paymentReceivedPaisa: 100000,
        feeExpensePaisa: 25000,
      );

      // ৩. স্বাধীন আয় ও সাধারণ খরচ (সবসময় অক্ষত থাকবে)
      await finRepo.addIndependentIncome(
        customerName: 'অন্য গ্রাহক',
        category: 'ফটোকপি',
        amountPaisa: 50000, // ৳৫০০
      );
      await finRepo.addGeneralExpense(
        amountPaisa: 20000, // ৳২০০
        category: 'চা-নাস্তা',
      );

      // সব আবেদন ডিলিট করা হলো
      await appRepo.deleteApplication(completedApp.id);
      await appRepo.deleteApplication(incompleteApp1.id);
      await appRepo.deleteApplication(incompleteApp2.id);

      // সক্রিয় আবেদনের তালিকায় ও রেফারেন্স খাতায় কোনো ডিলিট আবেদন থাকবে না
      final activeApps = await appRepo.getApplicationsWithFinancials();
      expect(activeApps, isEmpty);

      final refStats = await refRepo.getReferenceStats(ref.id);
      expect(refStats.applicationCount, 0);
      expect(refStats.totalDuePaisa, 0);

      // ক্যাশবইয়ে (unified_transactions_view) সম্পন্ন আবেদনের ৪টি + স্বাধীন আয় ১টি + সাধারণ খরচ ১টি = ৬টি লেনদেন থাকবে
      final cashbookTxs = await finRepo.getUnifiedTransactions();
      expect(cashbookTxs.length, 6);
      expect(
        cashbookTxs.any((t) => t.applicationId == incompleteApp1.id),
        isFalse,
      );
      expect(
        cashbookTxs.any((t) => t.applicationId == incompleteApp2.id),
        isFalse,
      );
      expect(
        cashbookTxs
            .where((t) => t.applicationId == completedApp.id)
            .length,
        4,
      );

      final cashbookIncome = cashbookTxs
          .where((t) => t.type == 'income')
          .fold<int>(0, (sum, t) => sum + t.amount);
      final cashbookExpense = cashbookTxs
          .where((t) => t.type == 'expense')
          .fold<int>(0, (sum, t) => sum + t.amount);

      expect(cashbookIncome, 850000); // ৳৮,০০০ (সম্পন্ন) + ৳৫০০ (স্বাধীন)
      expect(cashbookExpense, 170000); // ৳১,১০০ + ৳৪০০ (সম্পন্ন) + ৳২০০ (সাধারণ)

      // সামগ্রিক ও আজকের তারিখ-ফিল্টারড আর্থিক ওভারভিউতেও একই নিখুঁত হিসাব
      final overview = await finRepo.getShopFinancialOverview();
      expect(overview.totalApplicationReceived, 800000);
      expect(overview.totalIndependentIncome, 50000);
      expect(overview.totalApplicationExpense, 150000);
      expect(overview.totalGeneralExpense, 20000);
      expect(overview.netRealizedIncome.paisa, 680000); // ৳৮,৫০০ - ৳১,৭০০
      expect(overview.totalEffectiveDue, 0);

      final now = DateTime.now();
      final todayStart = DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
      final todayEnd =
          DateTime(now.year, now.month, now.day, 23, 59, 59, 999).millisecondsSinceEpoch;
      final todayOverview = await finRepo.getShopFinancialOverview(
        startDate: todayStart,
        endDate: todayEnd,
      );
      expect(todayOverview.totalApplicationReceived, 800000);
      expect(todayOverview.totalApplicationExpense, 150000);
      expect(todayOverview.netRealizedIncome.paisa, 680000);

      // অসম্পূর্ণ আবেদন রিস্টোর করলে তার হিসাব পুনরায় ফিরে আসবে
      await appRepo.restoreApplication(incompleteApp1.id);
      final afterRestoreOverview = await finRepo.getShopFinancialOverview();
      expect(afterRestoreOverview.totalApplicationReceived, 1000000); // +৳২,০০০
      expect(afterRestoreOverview.totalApplicationExpense, 200000); // +৳৫০০
      expect(afterRestoreOverview.totalEffectiveDue, 400000); // ৳৬,০০০ - ৳২,০০০
    });

    test(
        'পুরনো v4 ডেটাবেজ থেকে v6-এ আপগ্রেড করলে স্ন্যাপশট ট্রিগার সরে যায় ও সম্পন্ন ডিলিট আবেদনের লেনদেন ভিউতে ফিরে আসে',
        () async {
      final tempDir = Directory.systemTemp.createTempSync('rojob_v4_to_v6_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      final dbFile = File('${tempDir.path}/rojob_v4.sqlite');
      final now = DateTime.now().millisecondsSinceEpoch;

      final raw = raw_sqlite.sqlite3.open(dbFile.path);
      raw.execute('''
        CREATE TABLE persons (
          id TEXT PRIMARY KEY NOT NULL, name TEXT NOT NULL, phone TEXT NOT NULL,
          address TEXT, notes TEXT, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, deleted_at INTEGER
        );
        CREATE TABLE "references" (
          id TEXT PRIMARY KEY NOT NULL, name TEXT NOT NULL, phone TEXT NOT NULL,
          address TEXT, photo BLOB, notes TEXT, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, deleted_at INTEGER
        );
        CREATE TABLE offices (
          id TEXT PRIMARY KEY NOT NULL, name TEXT NOT NULL, custom_mouzas TEXT,
          created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, deleted_at INTEGER
        );
        CREATE TABLE applications (
          id TEXT PRIMARY KEY NOT NULL, applicant_id TEXT, applicant_name TEXT NOT NULL,
          applicant_phone TEXT NOT NULL, applicant_address TEXT, reference_id TEXT,
          reference_name TEXT, office_id TEXT, office_name TEXT NOT NULL, mouza TEXT,
          app_number TEXT, case_number TEXT, work_type TEXT NOT NULL,
          application_date INTEGER NOT NULL, status TEXT NOT NULL, agreed_amount INTEGER NOT NULL,
          is_marked_as_paid INTEGER NOT NULL DEFAULT 0, portal_phone TEXT, portal_password TEXT,
          notes TEXT, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, deleted_at INTEGER
        );
        CREATE TABLE payments (
          id TEXT PRIMARY KEY NOT NULL, application_id TEXT NOT NULL, amount INTEGER NOT NULL,
          date INTEGER NOT NULL, method TEXT NOT NULL, note TEXT, status_history_id TEXT,
          status_name TEXT, is_status_fee INTEGER NOT NULL DEFAULT 0,
          created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, deleted_at INTEGER
        );
        CREATE TABLE expenses (
          id TEXT PRIMARY KEY NOT NULL, application_id TEXT, amount INTEGER NOT NULL,
          category TEXT NOT NULL, date INTEGER NOT NULL, is_general INTEGER NOT NULL DEFAULT 0,
          note TEXT, status_history_id TEXT, status_name TEXT, is_status_exp INTEGER NOT NULL DEFAULT 0,
          created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, deleted_at INTEGER
        );
        CREATE TABLE independent_incomes (
          id TEXT PRIMARY KEY NOT NULL, customer_name TEXT, category TEXT NOT NULL,
          amount INTEGER NOT NULL, date INTEGER NOT NULL, payment_method TEXT NOT NULL,
          note TEXT, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, deleted_at INTEGER
        );
        CREATE TABLE status_history (
          id TEXT PRIMARY KEY NOT NULL, application_id TEXT NOT NULL, prev_status TEXT,
          new_status TEXT NOT NULL, changed_at INTEGER NOT NULL, note TEXT,
          created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, deleted_at INTEGER
        );
        CREATE TABLE documents (
          id TEXT PRIMARY KEY NOT NULL, application_id TEXT NOT NULL, file_name TEXT NOT NULL,
          file_type TEXT NOT NULL, file_data BLOB NOT NULL, file_size TEXT NOT NULL,
          created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, deleted_at INTEGER
        );
        CREATE TABLE tasks (
          id TEXT PRIMARY KEY NOT NULL, title TEXT NOT NULL, description TEXT,
          due_date INTEGER NOT NULL, priority TEXT NOT NULL, category TEXT NOT NULL,
          status TEXT NOT NULL, application_id TEXT, completed_at INTEGER,
          created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, deleted_at INTEGER
        );
        CREATE TABLE task_attachments (
          id TEXT PRIMARY KEY NOT NULL, task_id TEXT NOT NULL, file_name TEXT NOT NULL,
          file_type TEXT NOT NULL, file_data BLOB NOT NULL, file_size TEXT NOT NULL,
          created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, deleted_at INTEGER
        );
        CREATE TABLE work_types (
          id TEXT PRIMARY KEY NOT NULL, name TEXT NOT NULL, is_default INTEGER NOT NULL DEFAULT 0,
          sort_order INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, deleted_at INTEGER
        );
        CREATE TABLE expense_categories (
          id TEXT PRIMARY KEY NOT NULL, name TEXT NOT NULL, is_default INTEGER NOT NULL DEFAULT 0,
          sort_order INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, deleted_at INTEGER
        );
        CREATE TABLE income_categories (
          id TEXT PRIMARY KEY NOT NULL, name TEXT NOT NULL, is_default INTEGER NOT NULL DEFAULT 0,
          sort_order INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, deleted_at INTEGER
        );
        CREATE TABLE shop_settings (
          id TEXT PRIMARY KEY NOT NULL, shop_name TEXT NOT NULL, owner_name TEXT NOT NULL,
          phone TEXT NOT NULL, address TEXT, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, deleted_at INTEGER
        );
        CREATE TABLE proposal_print_batches (
          id TEXT PRIMARY KEY NOT NULL, batch_number TEXT NOT NULL, printed_at INTEGER NOT NULL,
          total_items INTEGER NOT NULL, pdf_bytes BLOB, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, deleted_at INTEGER
        );
        CREATE TABLE proposal_print_batch_items (
          id TEXT PRIMARY KEY NOT NULL, batch_id TEXT NOT NULL, application_id TEXT NOT NULL,
          status_history_id TEXT, applicant_name TEXT NOT NULL, case_number TEXT,
          office_name TEXT NOT NULL, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, deleted_at INTEGER
        );
        CREATE TRIGGER applications_snapshot_immutable
        BEFORE UPDATE ON applications
        FOR EACH ROW
        WHEN OLD.applicant_name IS NOT NEW.applicant_name
          OR OLD.office_name IS NOT NEW.office_name
        BEGIN
          SELECT RAISE(ABORT, 'application snapshot columns are immutable');
        END;
        CREATE VIEW unified_transactions_view AS
        SELECT p.id AS id, 'income' AS type, 'applicationPayment' AS source,
          CAST(p.amount AS INTEGER) AS amount, CAST(p.date AS INTEGER) AS date,
          'আবেদন কিস্তি জমা' AS category, p.application_id AS application_id,
          a.work_type || ' - ' || a.applicant_name AS application_title,
          a.applicant_name AS applicant_name, NULL AS customer_name,
          p.method AS payment_method, p.status_history_id AS status_history_id,
          p.status_name AS status_name, p.note AS note
        FROM payments p JOIN applications a ON p.application_id = a.id
        WHERE p.deleted_at IS NULL AND a.deleted_at IS NULL;

        INSERT INTO applications (
          id, applicant_name, applicant_phone, office_name, work_type,
          application_date, status, agreed_amount, is_marked_as_paid,
          created_at, updated_at, deleted_at
        ) VALUES (
          'comp-del-1', 'পুরনো সম্পন্ন গ্রাহক', '01711111111', 'সাভার অফিস', 'নামজারি',
          $now, 'সম্পন্ন', 500000, 0, $now, $now, $now
        ), (
          'inc-del-1', 'পুরনো অসম্পূর্ণ গ্রাহক', '01822222222', 'সাভার অফিস', 'নামজারি',
          $now, 'আবেদন', 500000, 0, $now, $now, $now
        ), (
          'active-1', 'সক্রিয় গ্রাহক', '01933333333', 'সাভার অফিস', 'নামজারি',
          $now, 'আবেদন', 500000, 0, $now, $now, NULL
        );
        INSERT INTO payments (
          id, application_id, amount, date, method, is_status_fee, created_at, updated_at
        ) VALUES
          ('p-comp', 'comp-del-1', 500000, $now, 'নগদ', 0, $now, $now),
          ('p-inc', 'inc-del-1', 200000, $now, 'নগদ', 0, $now, $now);
        PRAGMA user_version = 4;
      ''');
      raw.close();

      final upgradedDb = AppDatabase(NativeDatabase(dbFile));
      try {
        final ver =
            await upgradedDb.customSelect('PRAGMA user_version;').getSingle();
        expect(ver.read<int>('user_version'), AppDatabase.currentSchemaVersion);

        // ১. ট্রিগার অপসারণ হওয়ায় সক্রিয় আবেদনের নাম ও অফিস আপডেট করা যায়
        final upgradedAppRepo = ApplicationRepository(upgradedDb);
        await upgradedAppRepo.updateApplication(
          id: 'active-1',
          applicantName: 'নতুন সক্রিয় গ্রাহক',
          officeName: 'নতুন অফিস',
        );
        final updatedActive = await upgradedAppRepo.getApplication('active-1');
        expect(updatedActive!.applicantName, 'নতুন সক্রিয় গ্রাহক');
        expect(updatedActive.officeName, 'নতুন অফিস');

        // ২. আপগ্রেডেড ভিউতে সম্পন্ন ডিলিট আবেদনের টাকা থাকে, অসম্পূর্ণ ডিলিট আবেদনের থাকে না
        final upgradedFinRepo = FinanceRepository(upgradedDb);
        final txs = await upgradedFinRepo.getUnifiedTransactions();
        expect(txs.map((t) => t.id).toList(), ['p-comp']);
      } finally {
        await upgradedDb.close();
      }
    });
  });

  group('সম্পন্ন ও অসম্পূর্ণ আবেদন ডিলিট - UI Screen Tests', () {
    testWidgets(
        'ডিটেইল স্ক্রিন থেকে সম্পন্ন আবেদন ডিলিট করলে ক্যাশবই, আর্থিক ওভারভিউ ও রিপোর্টে তার হিসাব দেখা যায় এবং অসম্পূর্ণ ডিলিট আবেদনের হিসাব দেখা যায় না',
        (tester) async {
      tester.view.physicalSize = const Size(1440, 2800);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);

      final db = _createTestDb();
      addTearDown(() async => db.close());

      final appRepo = ApplicationRepository(db);
      final finRepo = FinanceRepository(db);

      // ১. সম্পন্ন আবেদন (৳৮,০০০ আয়, ৳১,১০০ খরচ)
      final completedApp = await appRepo.createApplication(
        applicantName: 'সম্পন্ন গ্রাহক',
        applicantPhone: '01711111111',
        officeName: 'উপজেলা ভূমি অফিস, সাভার',
        workType: 'নামজারি',
        agreedAmountPaisa: 800000,
        initialPaymentPaisa: 300000,
      );
      await appRepo.transitionStatus(
        applicationId: completedApp.id,
        newStatus: 'সম্পন্ন',
        paymentReceivedPaisa: 500000,
        feeExpensePaisa: 110000,
        feeExpenseCategory: 'ডিসিআর ফি',
      );

      // ২. অসম্পূর্ণ আবেদন (৳২,০০০ আয়, ৳৫০০ খরচ) -> ডিলিট
      final incompleteApp = await appRepo.createApplication(
        applicantName: 'অসম্পূর্ণ গ্রাহক',
        applicantPhone: '01822222222',
        officeName: 'উপজেলা ভূমি অফিস, সাভার',
        workType: 'মিস কেস',
        agreedAmountPaisa: 600000,
        initialPaymentPaisa: 200000,
      );
      await finRepo.addApplicationExpense(
        applicationId: incompleteApp.id,
        amountPaisa: 50000,
        category: 'যাতায়াত',
      );
      await appRepo.deleteApplication(incompleteApp.id);

      // ৩. ডিটেইল স্ক্রিন থেকে সম্পন্ন আবেদন ডিলিট ফ্লো যাচাই (নেভিগেটর স্ট্যাকে পুশ করে)
      final completedDemo =
          (await appRepo.getApplicationWithFinancials(completedApp.id))!
              .toDemoApplication();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            home: Builder(
              builder: (navCtx) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(navCtx).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              ApplicationDetailScreen(application: completedDemo),
                        ),
                      );
                    },
                    child: const Text('ডিটেইল খুলুন'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('ডিটেইল খুলুন'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('মুছে ফেলুন'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('ক্যাশবই ও আর্থিক বিবরণীতে সংরক্ষিত থাকবে'),
        findsOneWidget,
      );
      await tester.tap(find.text('হ্যাঁ, মুছুন'));
      await tester.pumpAndSettle();

      expect(await appRepo.getApplication(completedApp.id), isNull);

      // ৪. আর্থিক বিবরণী (FinancialOverviewScreen) যাচাই
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const MaterialApp(home: FinancialOverviewScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // মোট আদায় ৳৮,০০০, মোট খরচ ৳১,১০০, নিট ইনকাম ৳৬,৯০০, বকেয়া ৳০
      expect(find.text('৳৮,০০০'), findsWidgets);
      expect(find.text('৳১,১০০'), findsWidgets);
      expect(find.text('৳৬,৯০০'), findsWidgets);
      expect(find.text('৳০'), findsWidgets);

      // ৫. ক্যাশবই (TransactionHistoryScreen) যাচাই
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const MaterialApp(home: TransactionHistoryScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('সম্পন্ন গ্রাহক'), findsWidgets);
      expect(find.textContaining('অসম্পূর্ণ গ্রাহক'), findsNothing);

      // ৬. রিপোর্ট (ReportsScreen) যাচাই
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const MaterialApp(home: ReportsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('৳৮,০০০'), findsWidgets);

      // Drift StreamQueryStore ক্লোজ টাইমার নিষ্পত্তি
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    });
  });
}
