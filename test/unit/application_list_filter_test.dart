import 'package:bhumi_kajer_hisab/core/constants/app_colors.dart';
import 'package:bhumi_kajer_hisab/core/database/app_database.dart';
import 'package:bhumi_kajer_hisab/core/theme/app_theme.dart';
import 'package:bhumi_kajer_hisab/features/applications/domain/models/application_with_financials.dart';
import 'package:bhumi_kajer_hisab/features/applications/domain/models/proposal_print_models.dart';
import 'package:bhumi_kajer_hisab/features/applications/presentation/providers/application_providers.dart';
import 'package:bhumi_kajer_hisab/features/applications/presentation/providers/proposal_print_providers.dart';
import 'package:bhumi_kajer_hisab/features/applications/presentation/screens/application_list_screen.dart';
import 'package:bhumi_kajer_hisab/features/offices/presentation/providers/office_providers.dart';
import 'package:bhumi_kajer_hisab/features/settings/presentation/providers/settings_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget buildScreen(
    List<ApplicationWithFinancials> apps, {
    List<PendingProposalCandidate> pendingProposals = const [],
    Key? scopeKey,
  }) {
    return ProviderScope(
      key: scopeKey,
      overrides: [
        applicationsWithFinancialsStreamProvider
            .overrideWith((ref) => Stream.value(apps)),
        pendingProposalCandidatesStreamProvider
            .overrideWith((ref) => Stream.value(pendingProposals)),
        workTypesStreamProvider.overrideWith((ref) => Stream.value([])),
        officesStreamProvider.overrideWith((ref) => Stream.value([])),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: const ApplicationListScreen(),
      ),
    );
  }

  ApplicationWithFinancials makeApp({
    required String id,
    required String name,
    required String status,
    String workType = 'নামজারি',
    int totalReceivedPaisa = 500000,
  }) {
    final nowMs = DateTime(2026, 11, 10).millisecondsSinceEpoch;
    return ApplicationWithFinancials(
      application: Application(
        id: id,
        applicantId: 'person-$id',
        applicantName: name,
        applicantPhone: '01711223344',
        officeName: 'সাভার ভূমি অফিস',
        workType: workType,
        applicationDate: nowMs,
        status: status,
        agreedAmount: 500000,
        isMarkedAsPaid: 0,
        createdAt: nowMs,
        updatedAt: nowMs,
      ),
      totalReceivedPaisa: totalReceivedPaisa,
      totalExpensePaisa: 0,
    );
  }

  group('ApplicationListScreen filter pill colors & proposal banner sync', () {
    testWidgets('সিলেক্ট করা কুইক ফিল্টার চিপের টেক্সট সাদা নয় এবং রঙের সাথে সামঞ্জস্যপূর্ণ',
        (tester) async {
      await tester.pumpWidget(
        buildScreen([
          makeApp(id: '1', name: 'রজব', status: 'সম্পন্ন'),
        ]),
      );
      await tester.pumpAndSettle();

      final completedChip = find.text('সম্পন্ন (১)');
      await tester.ensureVisible(completedChip);
      await tester.pumpAndSettle();
      await tester.tap(completedChip);
      await tester.pumpAndSettle();

      final chipFinder = find.ancestor(
        of: find.text('সম্পন্ন (১)'),
        matching: find.byType(FilterChip),
      );
      final chip = tester.widget<FilterChip>(chipFinder);
      expect(chip.selected, isTrue);
      expect(chip.labelStyle?.color, isNot(Colors.white));
      expect(
        chip.labelStyle?.color,
        Color.lerp(AppColors.emerald, Colors.black, 0.22),
      );
    });

    testWidgets(
        'প্রস্তাব প্রেরণ সিলেক্টে সব প্রিন্ট করা থাকলে ব্যানার দেখায় না',
        (tester) async {
      await tester.pumpWidget(
        buildScreen(
          [makeApp(id: '1', name: 'রজব', status: 'প্রস্তাব প্রেরণ')],
          pendingProposals: const [],
        ),
      );
      await tester.pumpAndSettle();

      final proposalChipEmpty = find.text('প্রস্তাব প্রেরণ (১)');
      await tester.ensureVisible(proposalChipEmpty);
      await tester.pumpAndSettle();
      await tester.tap(proposalChipEmpty);
      await tester.pumpAndSettle();

      expect(
        find.text('প্রস্তাব প্রেরণের সব কেস আগে প্রিন্ট করা হয়েছে'),
        findsNothing,
      );
      expect(find.textContaining('প্রিন্ট বাকি আছে'), findsNothing);
    });

    testWidgets(
        'প্রস্তাব প্রেরণে প্রিন্ট বাকি থাকলে ব্যানার দেখায় ও সম্পন্ন-এ গেলে মুছে যায়',
        (tester) async {
      final pendingCandidate = PendingProposalCandidate(
        application: makeApp(
          id: '1',
          name: 'রজব',
          status: 'প্রস্তাব প্রেরণ',
        ).application,
        statusHistoryId: 'sh-1',
        statusEnteredAt: DateTime(2026, 11, 10).millisecondsSinceEpoch,
      );

      await tester.pumpWidget(
        buildScreen(
          [
            makeApp(id: '1', name: 'রজব', status: 'প্রস্তাব প্রেরণ'),
            makeApp(id: '2', name: 'করিম', status: 'সম্পন্ন'),
          ],
          pendingProposals: [pendingCandidate],
        ),
      );
      await tester.pumpAndSettle();

      final proposalChip = find.text('প্রস্তাব প্রেরণ (১)');
      await tester.ensureVisible(proposalChip);
      await tester.pumpAndSettle();
      await tester.tap(proposalChip);
      await tester.pumpAndSettle();

      expect(
        find.text('প্রিন্ট বাকি আছে: নতুন ১ টি কেস'),
        findsOneWidget,
      );
      expect(find.text('অবস্থা: প্রস্তাব প্রেরণ'), findsOneWidget);
      expect(find.text('রজব'), findsOneWidget);

      final completedChip = find.text('সম্পন্ন (১)');
      await tester.ensureVisible(completedChip);
      await tester.pumpAndSettle();
      await tester.tap(completedChip);
      await tester.pumpAndSettle();

      expect(find.textContaining('প্রিন্ট বাকি আছে'), findsNothing);
      expect(find.text('অবস্থা: প্রস্তাব প্রেরণ'), findsNothing);
      expect(find.text('মোট দেখানো হচ্ছে: ১ টি ফাইল'), findsOneWidget);
      expect(find.text('করিম'), findsOneWidget);
    });

    testWidgets('০ সংখ্যার কুইক ফিল্টার চিপগুলো লুকানো থাকে ও সক্রিয়গুলো নির্ধারিত ক্রমে থাকে',
        (tester) async {
      await tester.pumpWidget(buildScreen(const []));
      await tester.pumpAndSettle();

      expect(
        tester
            .widgetList<FilterChip>(find.byType(FilterChip))
            .map((chip) => (chip.label as Text).data ?? '')
            .toList(),
        ['সব (০)'],
      );

      final allStatusApps = [
        makeApp(id: '1', name: 'আবেদন-১', status: 'আবেদন'),
        makeApp(id: '2', name: 'প্রস্তাব-১', status: 'প্রস্তাব প্রেরণ'),
        makeApp(id: '3', name: 'শুনানি-১', status: 'শুনানি'),
        makeApp(id: '4', name: 'মঞ্জুর-১', status: 'মঞ্জুর'),
        makeApp(id: '5', name: 'নামঞ্জুর-১', status: 'নামঞ্জুর'),
        makeApp(id: '6', name: 'ডিসিআর-১', status: 'ডিসিআর প্রস্তুত'),
        makeApp(id: '7', name: 'অপেক্ষমাণ-১', status: 'অপেক্ষমাণ'),
        makeApp(id: '8', name: 'আপত্তি-১', status: 'আপত্তি'),
        makeApp(id: '9', name: 'সংশোধন-১', status: 'সংশোধন প্রয়োজন'),
        makeApp(
          id: '10',
          name: 'সম্পন্ন-১',
          status: 'সম্পন্ন',
          totalReceivedPaisa: 300000,
        ),
      ];

      await tester.pumpWidget(
        buildScreen(allStatusApps, scopeKey: UniqueKey()),
      );
      await tester.pumpAndSettle();

      final labels = tester
          .widgetList<FilterChip>(find.byType(FilterChip))
          .map((chip) => (chip.label as Text).data ?? '')
          .toList();

      expect(labels, [
        'সব (১০)',
        'চলমান (৮)',
        'আবেদন (১)',
        'প্রস্তাব প্রেরণ (১)',
        'শুনানি (১)',
        'মঞ্জুর (১)',
        'নামঞ্জুর (১)',
        'ডিসিআর প্রস্তুত (১)',
        'অপেক্ষমাণ (১)',
        'আপত্তি (১)',
        'সংশোধন প্রয়োজন (১)',
        'সম্পন্ন (১)',
        'বকেয়া আছে (১)',
      ]);
    });

    testWidgets('প্রতিটি কুইক ফিল্টার ও বটমশীট ফিল্টার সঠিকভাবে কাজ করে',
        (tester) async {
      final apps = [
        makeApp(id: '1', name: 'আবেদন-ব্যক্তি', status: 'আবেদন'),
        makeApp(id: '2', name: 'প্রস্তাব-ব্যক্তি', status: 'প্রস্তাব প্রেরণ'),
        makeApp(
          id: '3',
          name: 'শুনানি-নামজারি',
          status: 'শুনানি',
          workType: 'নামজারি',
        ),
        makeApp(
          id: '4',
          name: 'শুনানি-জমাভাগ',
          status: 'শুনানি',
          workType: 'জমাভাগ',
        ),
        makeApp(id: '5', name: 'মঞ্জুর-ব্যক্তি', status: 'মঞ্জুর'),
        makeApp(id: '6', name: 'নামঞ্জুর-ব্যক্তি', status: 'নামঞ্জুর'),
        makeApp(id: '7', name: 'ডিসিআর-ব্যক্তি', status: 'ডিসিআর প্রস্তুত'),
        makeApp(id: '8', name: 'অপেক্ষমাণ-ব্যক্তি', status: 'অপেক্ষমাণ'),
        makeApp(id: '9', name: 'আপত্তি-ব্যক্তি', status: 'আপত্তি'),
        makeApp(id: '10', name: 'সংশোধন-ব্যক্তি', status: 'সংশোধন প্রয়োজন'),
        makeApp(
          id: '11',
          name: 'সম্পন্ন-বকেয়া',
          status: 'সম্পন্ন',
          totalReceivedPaisa: 200000,
        ),
      ];

      await tester.pumpWidget(buildScreen(apps));
      await tester.pumpAndSettle();

      // শুনানি কুইক ফিল্টার সিলেক্ট করে বটমশীটে কাজের ধরন যোগ করা
      final hearingChip = find.text('শুনানি (২)');
      await tester.ensureVisible(hearingChip);
      await tester.pumpAndSettle();
      await tester.tap(hearingChip);
      await tester.pumpAndSettle();
      expect(find.text('মোট দেখানো হচ্ছে: ২ টি ফাইল'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.tune).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('জমাভাগ').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('ফিল্টার প্রয়োগ করুন'));
      await tester.pumpAndSettle();

      expect(find.text('মোট দেখানো হচ্ছে: ১ টি ফাইল'), findsOneWidget);
      expect(find.text('শুনানি-জমাভাগ'), findsOneWidget);

      // রিসেট ট্যাপ করলে সব ফিল্টার মুছে সব ফাইল দেখাবে
      await tester.tap(find.text('রিসেট'));
      await tester.pumpAndSettle();
      expect(find.text('মোট দেখানো হচ্ছে: ১১ টি ফাইল'), findsOneWidget);

      // প্রতিটি স্ট্যাটাস ও বকেয়া ফিল্টার যাচাই
      final expectedFilters = <String, String>{
        'চলমান (৯)': 'আবেদন-ব্যক্তি',
        'আবেদন (১)': 'আবেদন-ব্যক্তি',
        'প্রস্তাব প্রেরণ (১)': 'প্রস্তাব-ব্যক্তি',
        'মঞ্জুর (১)': 'মঞ্জুর-ব্যক্তি',
        'নামঞ্জুর (১)': 'নামঞ্জুর-ব্যক্তি',
        'ডিসিআর প্রস্তুত (১)': 'ডিসিআর-ব্যক্তি',
        'অপেক্ষমাণ (১)': 'অপেক্ষমাণ-ব্যক্তি',
        'আপত্তি (১)': 'আপত্তি-ব্যক্তি',
        'সংশোধন প্রয়োজন (১)': 'সংশোধন-ব্যক্তি',
        'সম্পন্ন (১)': 'সম্পন্ন-বকেয়া',
        'বকেয়া আছে (১)': 'সম্পন্ন-বকেয়া',
      };

      for (final entry in expectedFilters.entries) {
        final chipFinder = find.text(entry.key);
        await tester.ensureVisible(chipFinder);
        await tester.pumpAndSettle();
        await tester.tap(chipFinder);
        await tester.pumpAndSettle();
        expect(find.text(entry.value), findsOneWidget);
      }

      // বকেয়া আছে কুইক ফিল্টার থাকা অবস্থায় বটমশীট থেকে পরিশোধিত বাছাই করলে কনফ্লিক্ট হবে না
      await tester.tap(find.byIcon(Icons.tune).first);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('পরিশোধিত'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      final paidChip = find.text('পরিশোধিত').last;
      await tester.ensureVisible(paidChip);
      await tester.pumpAndSettle();
      await tester.tap(paidChip);
      await tester.pumpAndSettle();
      await tester.tap(find.text('ফিল্টার প্রয়োগ করুন'));
      await tester.pumpAndSettle();
      expect(find.text('মোট দেখানো হচ্ছে: ১০ টি ফাইল'), findsOneWidget);
    });
  });
}

