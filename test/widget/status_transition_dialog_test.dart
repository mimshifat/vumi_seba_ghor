import 'package:bhumi_kajer_hisab/core/database/app_database.dart';
import 'package:bhumi_kajer_hisab/core/database/database_provider.dart';
import 'package:bhumi_kajer_hisab/core/database/repository_providers.dart';
import 'package:bhumi_kajer_hisab/core/demo/demo_data.dart';
import 'package:bhumi_kajer_hisab/core/theme/app_theme.dart';
import 'package:bhumi_kajer_hisab/core/utils/money.dart';
import 'package:bhumi_kajer_hisab/features/applications/presentation/providers/application_providers.dart';
import 'package:bhumi_kajer_hisab/features/applications/presentation/screens/application_detail_screen.dart';
import 'package:bhumi_kajer_hisab/features/finance/presentation/providers/finance_providers.dart';
import 'package:bhumi_kajer_hisab/features/references/presentation/providers/reference_providers.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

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
  group('Status Change Dialog UI Rules', () {
    late AppDatabase db;
    late ApplicationRepository repo;
    late DemoApplication baseApp;

    setUp(() async {
      db = _createTestDb();
      repo = ApplicationRepository(db);
      final created = await repo.createApplication(
        applicantName: 'মো. রজব আলী',
        applicantPhone: '01711223344',
        officeName: 'চাঁপাইনবাবগঞ্জ সদর অফিস',
        workType: 'নামজারি',
        agreedAmountPaisa: 500000,
      );
      baseApp = DemoApplication(
        id: created.id,
        applicantId: created.applicantId ?? '',
        applicantName: created.applicantName,
        applicantPhone: created.applicantPhone,
        workType: created.workType,
        officeName: created.officeName,
        applicationDate: DateTime.fromMillisecondsSinceEpoch(created.applicationDate),
        status: created.status,
        agreedAmount: Money.fromPaisa(created.agreedAmount),
        receivedAmount: Money.zero,
        expenseAmount: Money.zero,
      );
    });

    tearDown(() async {
      await db.close();
    });

    Widget buildScreen() {
      return ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          applicationRepositoryProvider.overrideWithValue(repo),
          applicationsWithFinancialsStreamProvider.overrideWith(
            (ref) => repo.watchApplicationsWithFinancials(),
          ),
          applicationPaymentsProvider(baseApp.id).overrideWith(
            (ref) => db.financeDao.watchPaymentsForApplication(baseApp.id),
          ),
          applicationExpensesProvider(baseApp.id).overrideWith(
            (ref) => db.financeDao.watchExpensesForApplication(baseApp.id),
          ),
          applicationStatusHistoryProvider(baseApp.id).overrideWith(
            (ref) => repo.watchStatusHistory(baseApp.id),
          ),
          applicationDocumentsProvider(baseApp.id).overrideWith(
            (ref) => repo.watchDocuments(baseApp.id),
          ),
          referencesStreamProvider.overrideWith(
            (ref) => Stream.value(const []),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: ApplicationDetailScreen(application: baseApp),
        ),
      );
    }

    testWidgets(
        'ব্যবহৃত স্ট্যাটাস নিষ্ক্রিয় থাকে, প্রস্তাব প্রেরণ ও খরচ একবারই দেওয়া যায়',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(buildScreen());
      await tester.pumpAndSettle();

      // ১. 'অবস্থা বদলান' ডায়ালগ খোলা
      await tester.tap(find.text('অবস্থা বদলান'));
      await tester.pumpAndSettle();

      // 'আবেদন' ইতিমধ্যে ব্যবহৃত হওয়ায় এর ChoiceChip নিষ্ক্রিয় (onSelected == null)
      Finder chipFinderFor(String status) {
        return find.descendant(
          of: find.byType(Dialog),
          matching: find.ancestor(
            of: find.text(status),
            matching: find.byType(ChoiceChip),
          ),
        );
      }

      ChoiceChip chipFor(String status) {
        return tester.widget<ChoiceChip>(chipFinderFor(status));
      }

      expect(chipFor('আবেদন').onSelected, isNull);
      expect(chipFor('প্রস্তাব প্রেরণ').selected, isTrue);
      expect(chipFor('প্রস্তাব প্রেরণ').onSelected, isNotNull);

      // খরচ ৳৭০ দিয়ে 'প্রস্তাব প্রেরণ' সংরক্ষণ
      await tester.enterText(
        find.widgetWithText(TextField, 'খরচের পরিমাণ'),
        '70',
      );
      await tester.pump();
      await tester.tap(find.text('অবস্থা হালনাগাদ'));
      await tester.pumpAndSettle();

      final updatedAfterProposal = await repo.getApplication(baseApp.id);
      expect(updatedAfterProposal!.status, 'প্রস্তাব প্রেরণ');
      final expensesAfterProposal =
          await db.financeDao.getExpensesForApplication(baseApp.id);
      expect(expensesAfterProposal.length, 1);
      expect(expensesAfterProposal.first.amount, 7000);

      // ২. আবার 'অবস্থা বদলান' খুললে 'আবেদন' ও 'প্রস্তাব প্রেরণ' দুটোই নিষ্ক্রিয়
      await tester.tap(find.text('অবস্থা বদলান'));
      await tester.pumpAndSettle();

      expect(chipFor('আবেদন').onSelected, isNull);
      expect(chipFor('প্রস্তাব প্রেরণ').onSelected, isNull);
      expect(chipFor('প্রস্তাব প্রেরণ').selected, isFalse);
      expect(chipFor('শুনানি').selected, isTrue);

      // নিষ্ক্রিয় 'প্রস্তাব প্রেরণ' চিপে ট্যাপ করলেও সিলেকশন বদলাবে না
      await tester.tap(chipFinderFor('প্রস্তাব প্রেরণ'));
      await tester.pump();
      expect(chipFor('প্রস্তাব প্রেরণ').selected, isFalse);
      expect(chipFor('শুনানি').selected, isTrue);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    });
  });
}
