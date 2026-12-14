import 'dart:typed_data';

import 'package:bhumi_kajer_hisab/core/database/app_database.dart';
import 'package:bhumi_kajer_hisab/core/database/database_provider.dart';
import 'package:bhumi_kajer_hisab/core/database/repository_providers.dart';
import 'package:bhumi_kajer_hisab/core/demo/demo_data.dart';
import 'package:bhumi_kajer_hisab/core/theme/app_theme.dart';
import 'package:bhumi_kajer_hisab/core/utils/money.dart';
import 'package:bhumi_kajer_hisab/core/widgets/attachment_picker_sheet.dart';
import 'package:bhumi_kajer_hisab/features/applications/presentation/providers/application_providers.dart';
import 'package:bhumi_kajer_hisab/features/applications/presentation/screens/application_detail_screen.dart';
import 'package:bhumi_kajer_hisab/features/finance/presentation/providers/finance_providers.dart';
import 'package:bhumi_kajer_hisab/features/references/presentation/providers/reference_providers.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// 1x1 transparent PNG bytes for Image.memory rendering
final Uint8List _validPngBytesA = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

/// Second distinct 1x1 PNG (red pixel) to verify updates
final Uint8List _validPngBytesB = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x02, 0x00, 0x00, 0x00, 0x90, 0x77, 0x53,
  0xDE, 0x00, 0x00, 0x00, 0x0C, 0x49, 0x44, 0x41,
  0x54, 0x08, 0xD7, 0x63, 0xF8, 0xCF, 0xC0, 0x00,
  0x00, 0x03, 0x01, 0x01, 0x00, 0x18, 0xDD, 0x8D,
  0xB0, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E,
  0x44, 0xAE, 0x42, 0x60, 0x82,
]);

class _FakePhotoPickerDelegate implements AttachmentPickerDelegate {
  final PickedAttachment? galleryResult;
  final PickedAttachment? cameraResult;

  _FakePhotoPickerDelegate({
    this.galleryResult,
    this.cameraResult,
  });

  @override
  Future<PickedAttachment?> pickFromFileManager() async => null;

  @override
  Future<PickedAttachment?> pickFromGallery() async => galleryResult;

  @override
  Future<PickedAttachment?> captureFromCamera() async => cameraResult;

  @override
  Future<List<PickedAttachment>> pickMultipleFromFileManager() async => const [];

  @override
  Future<List<PickedAttachment>> pickMultipleFromGallery() async =>
      galleryResult != null ? [galleryResult!] : const [];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Applicant Profile Photo Repository & DAO', () {
    late AppDatabase db;
    late ApplicationRepository repo;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory(setup: (raw) {
        raw.execute('PRAGMA foreign_keys = ON');
      }));
      repo = ApplicationRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('প্রোফাইল ছবি যোগ, আপডেট ও ডিলিট সঠিকভাবে কাজ করে', () async {
      final created = await repo.createApplication(
        id: 'app-photo-1',
        applicantName: 'মোঃ আল মামুন',
        applicantPhone: '01744110115',
        officeName: 'ইউনিয়ন ভূমি অফিস, মহারাজপুর',
        workType: 'নামজারি',
        agreedAmountPaisa: 500000,
      );
      expect(created.applicantPhoto, isNull);

      // ছবি যোগ করা
      await repo.updateApplicantPhoto(
        applicationId: 'app-photo-1',
        photo: _validPngBytesA,
      );
      var fetched = await repo.getApplicationWithFinancials('app-photo-1');
      expect(fetched, isNotNull);
      expect(fetched!.application.applicantPhoto, equals(_validPngBytesA));
      expect(fetched.toDemoApplication().applicantPhoto, equals(_validPngBytesA));

      // ছবি আপডেট করা
      await repo.updateApplicantPhoto(
        applicationId: 'app-photo-1',
        photo: _validPngBytesB,
      );
      fetched = await repo.getApplicationWithFinancials('app-photo-1');
      expect(fetched!.application.applicantPhoto, equals(_validPngBytesB));

      // অন্যান্য ফিল্ড আপডেট করলেও ছবি অক্ষত থাকে
      await repo.updateApplication(
        id: 'app-photo-1',
        notes: 'নতুন নোট',
      );
      fetched = await repo.getApplicationWithFinancials('app-photo-1');
      expect(fetched!.application.applicantPhoto, equals(_validPngBytesB));

      // ছবি ডিলিট করা
      await repo.updateApplicantPhoto(
        applicationId: 'app-photo-1',
        photo: null,
      );
      fetched = await repo.getApplicationWithFinancials('app-photo-1');
      expect(fetched!.application.applicantPhoto, isNull);
    });
  });

  group('ApplicationDetailScreen Profile Photo Widget Flow', () {
    late AppDatabase db;
    late ApplicationRepository repo;
    late DemoApplication baseApp;

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory(setup: (raw) {
        raw.execute('PRAGMA foreign_keys = ON');
      }));
      repo = ApplicationRepository(db);

      final created = await repo.createApplication(
        id: 'app-ui-1',
        applicantName: 'মোঃ আল মামুন',
        applicantPhone: '01744110115',
        officeName: 'ইউনিয়ন ভূমি অফিস, মহারাজপুর',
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

    Widget buildScreen(_FakePhotoPickerDelegate delegate) {
      return ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          applicationRepositoryProvider.overrideWithValue(repo),
          applicationsWithFinancialsStreamProvider.overrideWith(
            (ref) => repo.watchApplicationsWithFinancials(),
          ),
          applicationPaymentsProvider(baseApp.id).overrideWith(
            (ref) => Stream.value(const []),
          ),
          applicationExpensesProvider(baseApp.id).overrideWith(
            (ref) => Stream.value(const []),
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
          home: ApplicationDetailScreen(
            application: baseApp,
            photoPickerDelegate: delegate,
          ),
        ),
      );
    }

    testWidgets('গ্যালারি থেকে যোগ, ক্যামেরা থেকে আপডেট, প্রিভিউ এবং মুছে ফেলা যায়',
        (tester) async {
      final delegate = _FakePhotoPickerDelegate(
        galleryResult: PickedAttachment(
          fileName: 'profile_gallery.png',
          bytes: _validPngBytesA,
          fileType: 'image',
          fileSize: '1 KB',
        ),
        cameraResult: PickedAttachment(
          fileName: 'profile_camera.png',
          bytes: _validPngBytesB,
          fileType: 'image',
          fileSize: '1 KB',
        ),
      );

      await tester.pumpWidget(buildScreen(delegate));
      await tester.pumpAndSettle();

      // ১. শুরুতে ছবি নেই, 'ছবি যোগ করুন' বাটন দেখা যাচ্ছে
      final addBtn = find.byKey(const Key('applicant_profile_photo_add_btn'));
      expect(addBtn, findsOneWidget);
      expect(find.byKey(const Key('applicant_profile_photo_update_btn')), findsNothing);
      expect(find.byKey(const Key('applicant_profile_photo_delete_btn')), findsNothing);

      // ২. 'ছবি যোগ করুন' চাপলে শুধু গ্যালারি ও ক্যামেরা অপশন আসে
      await tester.ensureVisible(addBtn);
      await tester.tap(addBtn);
      await tester.pumpAndSettle();

      expect(find.text('গ্যালারি'), findsOneWidget);
      expect(find.text('ক্যামেরা'), findsOneWidget);
      expect(find.text('ফাইল ম্যানেজার'), findsNothing);

      // গ্যালারি নির্বাচন
      await tester.tap(find.byKey(const Key('attachment_source_gallery')));
      await tester.pumpAndSettle();

      // ছবি ডাটাবেজে সংরক্ষিত হয়েছে এবং UI-তে দেখা যাচ্ছে
      var saved = await repo.getApplication('app-ui-1');
      expect(saved?.applicantPhoto, equals(_validPngBytesA));
      expect(find.byKey(const Key('applicant_profile_photo_update_btn')), findsOneWidget);
      expect(find.byKey(const Key('applicant_profile_photo_delete_btn')), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);

      // ৩. অ্যাভাটারে ট্যাপ করলে বড় প্রিভিউ ডায়ালগ ওপেন হয়
      final avatar = find.byKey(const Key('applicant_profile_photo_avatar'));
      await Scrollable.ensureVisible(tester.element(avatar), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.tap(avatar);
      await tester.pumpAndSettle();

      expect(find.byType(InteractiveViewer), findsOneWidget);
      // ডায়ালগ বন্ধ করি
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      // ৪. 'আপডেট' বাটনে ট্যাপ করে ক্যামেরা দিয়ে ছবি আপডেট
      final updateBtn = find.byKey(const Key('applicant_profile_photo_update_btn'));
      await Scrollable.ensureVisible(tester.element(updateBtn), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.tap(updateBtn);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('attachment_source_camera')));
      await tester.pumpAndSettle();

      // ক্যামেরা প্রিভিউ ডায়ালগে 'সংযুক্ত করুন' চাপি
      await tester.tap(find.text('সংযুক্ত করুন'));
      await tester.pumpAndSettle();

      saved = await repo.getApplication('app-ui-1');
      expect(saved?.applicantPhoto, equals(_validPngBytesB));

      // ৫. 'মুছুন' বাটনে ট্যাপ করে কনফার্ম করলে ছবি মুছে যায়
      final deleteBtn = find.byKey(const Key('applicant_profile_photo_delete_btn'));
      await Scrollable.ensureVisible(tester.element(deleteBtn), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();

      expect(find.text('প্রোফাইল ছবি মুছবেন?'), findsOneWidget);
      await tester.tap(find.text('হ্যাঁ, মুছুন'));
      await tester.pumpAndSettle();

      saved = await repo.getApplication('app-ui-1');
      expect(saved?.applicantPhoto, isNull);
      expect(find.byKey(const Key('applicant_profile_photo_add_btn')), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    });

    testWidgets('টেলিগ্রাম ব্যাকআপ রিস্টোরের পর ছবি না থাকলে বা খালি/ত্রুটিপূর্ণ বাইটস থাকলেও এরর ছাড়া দেখায়',
        (tester) async {
      // ১. ছবি নেই (টেলিগ্রাম রিস্টোরের পর যেমন null থাকে)
      await tester.pumpWidget(buildScreen(_FakePhotoPickerDelegate()));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('applicant_profile_photo_add_btn')), findsOneWidget);
      expect(find.text('মোঃ আল মামুন'), findsWidgets);

      // ২. খালি বাইটস (Uint8List(0))
      await repo.updateApplicantPhoto(
        applicationId: baseApp.id,
        photo: Uint8List(0),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('applicant_profile_photo_add_btn')), findsOneWidget);

      // ৩. ত্রুটিপূর্ণ/অকার্যকর ইমেজ বাইটস থাকলেও ক্র্যাশ ছাড়া ফলব্যাক আইকন দেখায়
      await repo.updateApplicantPhoto(
        applicationId: baseApp.id,
        photo: Uint8List.fromList([1, 2, 3, 4, 5]),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('applicant_profile_photo_update_btn')), findsOneWidget);
      expect(find.byKey(const Key('applicant_profile_photo_delete_btn')), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    });
  });
}
