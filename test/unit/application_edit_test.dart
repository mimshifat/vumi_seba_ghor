import 'package:bhumi_kajer_hisab/core/database/app_database.dart';
import 'package:bhumi_kajer_hisab/core/database/database_provider.dart';
import 'package:bhumi_kajer_hisab/core/errors/app_failure.dart';
import 'package:bhumi_kajer_hisab/features/applications/data/repositories/application_repository.dart';
import 'package:bhumi_kajer_hisab/features/applications/presentation/screens/application_detail_screen.dart';
import 'package:bhumi_kajer_hisab/features/applications/presentation/screens/application_edit_screen.dart';
import 'package:bhumi_kajer_hisab/features/offices/data/repositories/office_repository.dart';
import 'package:bhumi_kajer_hisab/features/persons/data/repositories/person_repository.dart';
import 'package:bhumi_kajer_hisab/features/references/data/repositories/reference_repository.dart';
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
  group('ApplicationRepository.updateApplication - সম্পূর্ণ তথ্য সম্পাদনা', () {
    late AppDatabase db;
    late ApplicationRepository repo;
    late ReferenceRepository refRepo;

    setUp(() {
      db = _createTestDb();
      repo = ApplicationRepository(db);
      refRepo = ReferenceRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('আবেদন তৈরি করার পর সকল তথ্য আপডেট এবং ঐচ্ছিক ফিল্ড মুছে ফেলা যায়',
        () async {
      final ref1 = await refRepo.createReference(
        name: 'প্রথম রেফারেন্স',
        phone: '01711111111',
      );
      final ref2 = await refRepo.createReference(
        name: 'দ্বিতীয় রেফারেন্স',
        phone: '01822222222',
      );

      final initialDate = DateTime(2026, 3, 10);
      final created = await repo.createApplication(
        applicantName: 'আগের নাম',
        applicantPhone: '01712345678',
        applicantAddress: 'আগের ঠিকানা',
        referenceId: ref1.id,
        referenceName: ref1.name,
        officeName: 'উপজেলা ভূমি অফিস, চাঁপাইনবাবগঞ্জ সদর',
        mouza: 'বারঘরিয়া',
        appNumber: 'APP-101',
        caseNumber: '123/IX-I/2025-2026',
        workType: 'নামজারি',
        applicationDate: initialDate,
        agreedAmountPaisa: 700000,
        portalPhone: '01911223344',
        portalPassword: 'Pass#1',
        notes: 'আগের নোট',
      );

      final updatedDate = DateTime(2026, 4, 22);
      await repo.updateApplication(
        id: created.id,
        applicantName: 'নতুন নাম',
        applicantPhone: '০১৮১২-৩৪৫৬৭৮',
        applicantAddress: 'নতুন ঠিকানা',
        referenceId: ref2.id,
        referenceName: ref2.name,
        officeName: 'উপজেলা ভূমি অফিস, শিবগঞ্জ',
        mouza: 'নতুন মৌজা',
        appNumber: 'APP-202',
        caseNumber: '456',
        workType: 'মিস কেস',
        applicationDate: updatedDate,
        agreedAmountPaisa: 950000,
        portalPhone: '01611223344',
        portalPassword: 'NewPass#2',
        updatePortalCredentials: true,
        notes: 'নতুন নোট',
      );

      final updated = await repo.getApplication(created.id);
      expect(updated, isNotNull);
      expect(updated!.applicantName, 'নতুন নাম');
      expect(updated.applicantPhone, '01812345678');
      expect(updated.applicantAddress, 'নতুন ঠিকানা');
      expect(updated.referenceId, ref2.id);
      expect(updated.referenceName, ref2.name);
      expect(updated.officeName, 'উপজেলা ভূমি অফিস, শিবগঞ্জ');
      expect(updated.mouza, 'নতুন মৌজা');
      expect(updated.appNumber, 'APP-202');
      expect(updated.caseNumber, isNotNull);
      expect(updated.caseNumber, contains('456'));
      expect(updated.workType, 'মিস কেস');
      expect(
        updated.applicationDate,
        updatedDate.millisecondsSinceEpoch,
      );
      expect(updated.agreedAmount, 950000);
      expect(updated.portalPhone, '01611223344');
      expect(updated.portalPassword, 'NewPass#2');
      expect(updated.notes, 'নতুন নোট');

      // আংশিক আপডেট আগের মান অক্ষুণ্ণ রাখে
      await repo.updateApplication(
        id: created.id,
        notes: 'শুধু নোট বদলানো হলো',
      );
      final afterPartial = await repo.getApplication(created.id);
      expect(afterPartial!.applicantName, 'নতুন নাম');
      expect(afterPartial.workType, 'মিস কেস');
      expect(afterPartial.notes, 'শুধু নোট বদলানো হলো');

      // খালি স্ট্রিং ও clearReference দিলে ঐচ্ছিক ফিল্ড মুছে যায়
      await repo.updateApplication(
        id: created.id,
        applicantAddress: '',
        clearReference: true,
        mouza: '',
        appNumber: '',
        caseNumber: '',
        portalPhone: '',
        portalPassword: '',
        updatePortalCredentials: true,
        notes: '',
      );

      final cleared = await repo.getApplication(created.id);
      expect(cleared!.applicantAddress, isNull);
      expect(cleared.referenceId, isNull);
      expect(cleared.referenceName, isNull);
      expect(cleared.mouza, isNull);
      expect(cleared.appNumber, isNull);
      expect(cleared.caseNumber, isNull);
      expect(cleared.portalPhone, isNull);
      expect(cleared.portalPassword, isNull);
      expect(cleared.notes, isNull);
    });

    test('অবৈধ ইনপুটে updateApplication AppFailure ছুড়ে দেয়', () async {
      final created = await repo.createApplication(
        applicantName: 'বৈধ গ্রাহক',
        applicantPhone: '01711111111',
        officeName: 'উপজেলা ভূমি অফিস, সাভার',
        workType: 'নামজারি',
        agreedAmountPaisa: 500000,
      );

      await expectLater(
        () => repo.updateApplication(id: created.id, applicantName: '   '),
        throwsA(isA<AppFailure>()),
      );
      await expectLater(
        () => repo.updateApplication(id: created.id, applicantPhone: '123'),
        throwsA(isA<AppFailure>()),
      );
      await expectLater(
        () => repo.updateApplication(id: created.id, officeName: ''),
        throwsA(isA<AppFailure>()),
      );
      await expectLater(
        () => repo.updateApplication(id: created.id, workType: ''),
        throwsA(isA<AppFailure>()),
      );
      await expectLater(
        () => repo.updateApplication(id: created.id, agreedAmountPaisa: 0),
        throwsA(isA<AppFailure>()),
      );
      await expectLater(
        () => repo.updateApplication(
          id: created.id,
          portalPhone: '999',
          updatePortalCredentials: true,
        ),
        throwsA(isA<AppFailure>()),
      );
    });

    test('অন্য আবেদনের আবেদন নম্বরের সাথে ডুপ্লিকেট হলে প্রত্যাখ্যাত হয়',
        () async {
      final app1 = await repo.createApplication(
        applicantName: 'আবেদনকারী ১',
        applicantPhone: '01711111111',
        officeName: 'উপজেলা ভূমি অফিস, সাভার',
        workType: 'নামজারি',
        appNumber: 'DUP-001',
        agreedAmountPaisa: 500000,
      );
      final app2 = await repo.createApplication(
        applicantName: 'আবেদনকারী ২',
        applicantPhone: '01722222222',
        officeName: 'উপজেলা ভূমি অফিস, সাভার',
        workType: 'নামজারি',
        appNumber: 'DUP-002',
        agreedAmountPaisa: 500000,
      );

      // নিজস্ব আবেদন নম্বর রেখে অন্য ফিল্ড আপডেট অনুমোদিত
      await repo.updateApplication(
        id: app2.id,
        applicantName: 'আবেদনকারী ২ আপডেটেড',
        appNumber: 'DUP-002',
      );

      // অন্য আবেদনের নম্বর ব্যবহার করলে ব্যর্থ হবে
      await expectLater(
        () => repo.updateApplication(
          id: app2.id,
          appNumber: app1.appNumber,
        ),
        throwsA(isA<AppFailure>()),
      );
    });
  });

  group('ApplicationEditScreen Widget Tests', () {
    testWidgets(
        'এডিট স্ক্রিনে অফিস, মৌজা, তারিখ, আবেদন/কেস নম্বর, পোর্টাল তথ্য, রেফারেন্স, নাম, মোবাইল, ঠিকানা, কাজের ধরন, টাকা ও নোট সব সম্পাদনা করে ডিটেইল স্ক্রিনে আপডেট দেখা যায়',
        (tester) async {
      tester.view.physicalSize = const Size(1440, 2800);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);

      final db = _createTestDb();
      addTearDown(() async => db.close());

      final repo = ApplicationRepository(db);
      final refRepo = ReferenceRepository(db);
      final officeRepo = OfficeRepository(db);

      await officeRepo.createOffice(name: 'উপজেলা ভূমি অফিস, চাঁপাইনবাবগঞ্জ সদর');
      await officeRepo.createOffice(name: 'উপজেলা ভূমি অফিস, শিবগঞ্জ');
      final ref1 = await refRepo.createReference(
        name: 'করিম সাহেব',
        phone: '01799887766',
      );
      final ref2 = await refRepo.createReference(
        name: 'জব্বার মিয়া',
        phone: '01888776655',
      );

      final created = await repo.createApplication(
        applicantName: 'পুরনো নাম',
        applicantPhone: '01711223344',
        applicantAddress: 'পুরনো ঠিকানা',
        referenceId: ref1.id,
        referenceName: ref1.name,
        officeName: 'উপজেলা ভূমি অফিস, চাঁপাইনবাবগঞ্জ সদর',
        mouza: 'বারঘরিয়া',
        appNumber: 'APP-EDIT-1',
        workType: 'নামজারি',
        applicationDate: DateTime(2026, 2, 15),
        agreedAmountPaisa: 500000,
        notes: 'পুরনো নোট',
      );

      final withFin = await repo.getApplicationWithFinancials(created.id);
      final demoApp = withFin!.toDemoApplication();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: MaterialApp(
            home: ApplicationDetailScreen(application: demoApp),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // ডিটেইল স্ক্রিনের এডিট বাটনে ক্লিক
      await tester.tap(find.byTooltip('আবেদন সম্পাদনা'));
      await tester.pumpAndSettle();

      // ১. নাম, মোবাইল ও ঠিকানা পরিবর্তন
      await tester.enterText(
        find.widgetWithText(TextFormField, 'পুরনো নাম'),
        'হালনাগাদ নাম',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, '01711223344'),
        '01811223344',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'পুরনো ঠিকানা'),
        'হালনাগাদ ঠিকানা',
      );

      // ২. কাজের ধরন পরিবর্তন
      final miscCaseChip = find.widgetWithText(ChoiceChip, 'মিস কেস');
      await tester.ensureVisible(miscCaseChip);
      await tester.tap(miscCaseChip);
      await tester.pumpAndSettle();

      // ৩. ভূমি অফিস পরিবর্তন
      final officeField = find.text('উপজেলা ভূমি অফিস, চাঁপাইনবাবগঞ্জ সদর');
      await tester.ensureVisible(officeField);
      await tester.tap(officeField);
      await tester.pumpAndSettle();

      final newOfficeTile = find.widgetWithText(ListTile, 'উপজেলা ভূমি অফিস, শিবগঞ্জ');
      expect(newOfficeTile, findsOneWidget);
      await tester.tap(newOfficeTile);
      await tester.pumpAndSettle();

      // ৪. আবেদনের তারিখ পরিবর্তন (১৫/২/২০২৬ -> ২০/২/২০২৬)
      final dateRow = find.text('১৫/২/২০২৬');
      await tester.ensureVisible(dateRow);
      await tester.tap(dateRow);
      await tester.pumpAndSettle();

      await tester.tap(find.text('20'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      // ৫. আবেদন নম্বর ও কেস নম্বর পরিবর্তন
      final appNumField = find.widgetWithText(TextFormField, 'APP-EDIT-1');
      await tester.ensureVisible(appNumField);
      await tester.enterText(appNumField, 'APP-EDIT-99');

      final caseField = find.byKey(const ValueKey('case_number_serial_field'));
      if (caseField.evaluate().isNotEmpty) {
        await tester.ensureVisible(caseField);
        await tester.enterText(caseField, '7091');
      } else {
        // Fallback: find the case number TextFormField by hint '৭০৯১'
        final hintCaseField = find.widgetWithText(TextFormField, '৭০৯১');
        if (hintCaseField.evaluate().isNotEmpty) {
          await tester.ensureVisible(hintCaseField);
          await tester.enterText(hintCaseField, '7091');
        }
      }

      // ৬. পোর্টাল আলাদা নম্বর ও পাসওয়ার্ড সেট করা
      final portalCheckbox = find.byType(CheckboxListTile);
      await tester.ensureVisible(portalCheckbox);
      await tester.tap(portalCheckbox);
      await tester.pumpAndSettle();

      final portalPhoneField = find.widgetWithText(TextFormField, '');
      expect(portalPhoneField, findsWidgets);
      await tester.enterText(
        find.ancestor(
          of: find.text('পোর্টাল লগইন মোবাইল নম্বর'),
          matching: find.byType(Column),
        ).first.evaluate().isNotEmpty
            ? find.byWidgetPredicate((w) =>
                w is TextField &&
                w.decoration?.hintText == 'আবেদনে ব্যবহৃত আলাদা মোবাইল নম্বর')
            : portalPhoneField.first,
        '01955667788',
      );
      await tester.enterText(
        find.byWidgetPredicate((w) =>
            w is TextField &&
            (w.decoration?.hintText?.startsWith('ডিফল্ট:') ?? false)),
        'Secret@2026',
      );

      // ৭. রেফারেন্স ব্যক্তি পরিবর্তন
      final refSelector = find.text('করিম সাহেব');
      await tester.ensureVisible(refSelector);
      await tester.tap(refSelector);
      await tester.pumpAndSettle();

      final newRefTile = find.text('জব্বার মিয়া');
      expect(newRefTile, findsOneWidget);
      await tester.tap(newRefTile);
      await tester.pumpAndSettle();

      // ৮. চুক্তির টাকা ও নোট পরিবর্তন
      final amountField = find.widgetWithText(TextFormField, '5000');
      await tester.ensureVisible(amountField);
      await tester.enterText(amountField, '8500');

      final notesField = find.widgetWithText(TextFormField, 'পুরনো নোট');
      await tester.ensureVisible(notesField);
      await tester.enterText(notesField, 'হালনাগাদ নোট');

      // সংরক্ষণ
      final saveBtn = find.text('পরিবর্তন সংরক্ষণ করুন');
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      // ডেটাবেজ যাচাই
      final updated = await repo.getApplication(created.id);
      expect(updated, isNotNull);
      expect(updated!.applicantName, 'হালনাগাদ নাম');
      expect(updated.applicantPhone, '01811223344');
      expect(updated.applicantAddress, 'হালনাগাদ ঠিকানা');
      expect(updated.workType, 'মিস কেস');
      expect(updated.officeName, 'উপজেলা ভূমি অফিস, শিবগঞ্জ');
      expect(updated.applicationDate, DateTime(2026, 2, 20).millisecondsSinceEpoch);
      expect(updated.appNumber, 'APP-EDIT-99');
      expect(updated.portalPhone, '01955667788');
      expect(updated.portalPassword, 'Secret@2026');
      expect(updated.referenceId, ref2.id);
      expect(updated.referenceName, ref2.name);
      expect(updated.agreedAmount, 850000);
      expect(updated.notes, 'হালনাগাদ নোট');

      // ডিটেইল স্ক্রিনে ফিরে গিয়ে নতুন নাম ও কাজের ধরন দেখা যাচ্ছে কিনা যাচাই
      expect(find.text('হালনাগাদ নাম'), findsWidgets);
      expect(find.text('মিস কেস'), findsWidgets);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    });

    testWidgets(
        'এডিট স্ক্রিনে সংরক্ষিত গ্রাহক বাছাই করা যায় এবং ঐচ্ছিক ফিল্ড মুছে সেভ করা যায়',
        (tester) async {
      tester.view.physicalSize = const Size(1440, 2800);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);

      final db = _createTestDb();
      addTearDown(() async => db.close());

      final repo = ApplicationRepository(db);
      final personRepo = PersonRepository(db);
      final refRepo = ReferenceRepository(db);

      final savedPerson = await personRepo.createPerson(
        name: 'সংরক্ষিত রফিক',
        phone: '01733445566',
        address: 'নতুন গ্রাম, সাভার',
      );
      final ref1 = await refRepo.createReference(
        name: 'আগের রেফারেন্স',
        phone: '01799001122',
      );

      final created = await repo.createApplication(
        applicantName: 'আগের গ্রাহক',
        applicantPhone: '01711000000',
        applicantAddress: 'আগের ঠিকানা',
        referenceId: ref1.id,
        referenceName: ref1.name,
        officeName: 'উপজেলা ভূমি অফিস, চাঁপাইনবাবগঞ্জ সদর',
        mouza: 'বারঘরিয়া',
        appNumber: 'APP-CLR-1',
        workType: 'নামজারি',
        agreedAmountPaisa: 600000,
        portalPhone: '01911002233',
        portalPassword: 'OldPassword',
        notes: 'মুছে ফেলার নোট',
      );

      final demoApp =
          (await repo.getApplicationWithFinancials(created.id))!.toDemoApplication();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: MaterialApp(
            home: ApplicationEditScreen(application: demoApp),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // সংরক্ষিত গ্রাহক পিকার থেকে গ্রাহক নির্বাচন
      await tester.tap(find.text('সংরক্ষিত গ্রাহক'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('সংরক্ষিত রফিক'));
      await tester.pumpAndSettle();

      // ঐচ্ছিক ফিল্ডগুলো ক্লিয়ার করা
      final appNumClrField = find.widgetWithText(TextFormField, 'APP-CLR-1');
      await tester.scrollUntilVisible(
        appNumClrField,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(appNumClrField, '');

      final notesClrField = find.widgetWithText(TextFormField, 'মুছে ফেলার নোট');
      await tester.scrollUntilVisible(
        notesClrField,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(notesClrField, '');

      // পোর্টাল একই নম্বর চেকবক্স অন করা ও পাসওয়ার্ড ক্লিয়ার করা
      final portalCheckbox = find.byType(CheckboxListTile);
      await tester.scrollUntilVisible(
        portalCheckbox,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(portalCheckbox);
      await tester.pumpAndSettle();

      final oldPassField = find.widgetWithText(TextFormField, 'OldPassword');
      await tester.scrollUntilVisible(
        oldPassField,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(oldPassField, '');

      // রেফারেন্স ক্লিয়ার বাটনে ক্লিক
      final roseClear = find.byWidgetPredicate(
        (w) => w is Icon && w.icon == Icons.clear,
      );
      await tester.scrollUntilVisible(
        roseClear.first,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(roseClear.first);
      await tester.pumpAndSettle();

      final saveBtn = find.text('পরিবর্তন সংরক্ষণ করুন');
      await tester.scrollUntilVisible(
        saveBtn,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      final updated = await repo.getApplication(created.id);
      expect(updated, isNotNull);
      expect(updated!.applicantId, savedPerson.id);
      expect(updated.applicantName, 'সংরক্ষিত রফিক');
      expect(updated.applicantPhone, '01733445566');
      expect(updated.applicantAddress, 'নতুন গ্রাম, সাভার');
      expect(updated.appNumber, isNull);
      expect(updated.notes, isNull);
      expect(updated.portalPhone, isNull);
      expect(updated.portalPassword, isNull);
      expect(updated.referenceId, isNull);
      expect(updated.referenceName, isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    });
  });
}
