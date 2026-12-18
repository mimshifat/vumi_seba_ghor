import 'package:bhumi_kajer_hisab/core/database/app_database.dart';
import 'package:bhumi_kajer_hisab/core/theme/app_theme.dart';
import 'package:bhumi_kajer_hisab/features/applications/domain/models/application_with_financials.dart';
import 'package:bhumi_kajer_hisab/features/applications/presentation/providers/application_providers.dart';
import 'package:bhumi_kajer_hisab/features/applications/presentation/providers/proposal_print_providers.dart';
import 'package:bhumi_kajer_hisab/features/applications/presentation/screens/application_list_screen.dart';
import 'package:bhumi_kajer_hisab/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:bhumi_kajer_hisab/features/offices/presentation/providers/office_providers.dart';
import 'package:bhumi_kajer_hisab/features/settings/presentation/providers/settings_providers.dart';
import 'package:bhumi_kajer_hisab/features/tasks/presentation/providers/task_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestShell extends StatefulWidget {
  const _TestShell();

  @override
  State<_TestShell> createState() => _TestShellState();
}

class _TestShellState extends State<_TestShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          DashboardScreen(
            onNavigateTab: (i) => setState(() => _index = i),
          ),
          const ApplicationListScreen(),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _index,
        onTap: (i) => setState(() => _index = i),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.dashboard),
            label: 'ড্যাশবোর্ড',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.description),
            label: 'আবেদন',
          ),
        ],
      ),
    );
  }
}

ApplicationWithFinancials _makeApp({
  required String id,
  required String name,
  required String status,
}) {
  final nowMs = DateTime(2026, 11, 10).millisecondsSinceEpoch;
  return ApplicationWithFinancials(
    application: Application(
      id: id,
      applicantId: 'person-$id',
      applicantName: name,
      applicantPhone: '01711223344',
      officeName: 'সাভার ভূমি অফিস',
      workType: 'নামজারি',
      applicationDate: nowMs,
      status: status,
      agreedAmount: 500000,
      isMarkedAsPaid: 0,
      createdAt: nowMs,
      updatedAt: nowMs,
    ),
    totalReceivedPaisa: 500000,
    totalExpensePaisa: 0,
  );
}

Widget _buildTestApp(List<ApplicationWithFinancials> apps) {
  return ProviderScope(
    overrides: [
      applicationsWithFinancialsStreamProvider
          .overrideWith((ref) => Stream.value(apps)),
      todayTasksCountProvider.overrideWith((ref) => Stream.value(2)),
      tasksStreamProvider.overrideWith((ref) => Stream.value([])),
      pendingProposalCandidatesStreamProvider
          .overrideWith((ref) => Stream.value([])),
      workTypesStreamProvider.overrideWith((ref) => Stream.value([])),
      officesStreamProvider.overrideWith((ref) => Stream.value([])),
    ],
    child: MaterialApp(
      theme: AppTheme.lightTheme,
      home: const _TestShell(),
    ),
  );
}

void main() {
  group('Dashboard 9 status cards (3x3) & navigation filtering', () {
    testWidgets(
      'সাম্প্রতিক ফাইলের অগ্রগতি সরানো হয়েছে এবং ৯টি কার্ড প্রতি সারিতে ৩টি করে সঠিক ক্রমে দেখায়',
      (tester) async {
        final apps = [
          _makeApp(id: '1', name: 'ফাইল-আবেদন', status: 'আবেদন'),
          _makeApp(id: '2', name: 'ফাইল-প্রস্তাব', status: 'প্রস্তাব প্রেরণ'),
          _makeApp(id: '3', name: 'ফাইল-শুনানি', status: 'শুনানি'),
          _makeApp(id: '4', name: 'ফাইল-মঞ্জুর', status: 'মঞ্জুর'),
          _makeApp(id: '5', name: 'ফাইল-সম্পন্ন', status: 'সম্পন্ন'),
          _makeApp(id: '6', name: 'ফাইল-নামঞ্জুর', status: 'নামঞ্জুর'),
          // অপেক্ষমাণ purposely 0 to test zero handling
        ];

        await tester.pumpWidget(_buildTestApp(apps));
        await tester.pumpAndSettle();

        // Recent applications section must be removed
        expect(find.text('সাম্প্রতিক ফাইলের অগ্রগতি'), findsNothing);
        expect(find.text('কোনো সাম্প্রতিক আবেদন পাওয়া যায়নি'), findsNothing);

        // Verify all 9 cards appear in exact left-to-right, top-to-bottom 3x3 sequence
        const expectedLabels = [
          'চলমান',
          'আবেদন',
          'প্রস্তাব',
          'শুনানি',
          'মঞ্জুর',
          'সম্পন্ন',
          'নামঞ্জুর',
          'অপেক্ষমাণ',
          'আজকের কাজ',
        ];

        final positions = <Offset>[];
        for (final label in expectedLabels) {
          final finder = find.descendant(
            of: find.byType(DashboardScreen),
            matching: find.text(label),
          );
          expect(finder, findsWidgets, reason: '$label should be on dashboard');
          positions.add(tester.getCenter(finder.last));
        }

        // Row 1: indices 0, 1, 2 (চলমান, আবেদন, প্রস্তাব)
        for (var i = 0; i < 2; i++) {
          expect(positions[i].dx, lessThan(positions[i + 1].dx));
          expect((positions[i].dy - positions[i + 1].dy).abs(), lessThan(5));
        }
        // Row 2 is below Row 1: indices 3, 4, 5 (শুনানি, মঞ্জুর, সম্পন্ন)
        expect(positions[3].dy, greaterThan(positions[0].dy));
        for (var i = 3; i < 5; i++) {
          expect(positions[i].dx, lessThan(positions[i + 1].dx));
          expect((positions[i].dy - positions[i + 1].dy).abs(), lessThan(5));
        }
        // Row 3 is below Row 2: indices 6, 7, 8 (নামঞ্জুর, অপেক্ষমাণ, আজকের কাজ)
        expect(positions[6].dy, greaterThan(positions[3].dy));
        for (var i = 6; i < 8; i++) {
          expect(positions[i].dx, lessThan(positions[i + 1].dx));
          expect((positions[i].dy - positions[i + 1].dy).abs(), lessThan(5));
        }

        // Quick Actions has 3 items in one row and 'সম্পন্ন' is no longer duplicated there
        expect(
          find.descendant(
            of: find.byType(DashboardScreen),
            matching: find.text('সম্পন্ন'),
          ),
          findsOneWidget,
        );
        const quickLabels = ['নতুন আবেদন', 'নতুন কাজ', 'গ্রাহক খাতা'];
        final quickPositions = [
          for (final q in quickLabels)
            tester.getCenter(
              find.descendant(
                of: find.byType(DashboardScreen),
                matching: find.text(q),
              ),
            ),
        ];
        for (var i = 0; i < 2; i++) {
          expect(quickPositions[i].dx, lessThan(quickPositions[i + 1].dx));
          expect((quickPositions[i].dy - quickPositions[i + 1].dy).abs(),
              lessThan(5));
        }
      },
    );

    testWidgets(
      'আজকের কাজ কার্ডে ট্যাপ করলে কাজের তালিকা স্ক্রিন খোলে',
      (tester) async {
        await tester.pumpWidget(_buildTestApp(const []));
        await tester.pumpAndSettle();

        final todayTaskCard = find.descendant(
          of: find.byType(DashboardScreen),
          matching: find.text('আজকের কাজ'),
        );
        await tester.ensureVisible(todayTaskCard.last);
        await tester.pumpAndSettle();
        await tester.tap(todayTaskCard.last);
        await tester.pumpAndSettle();

        expect(find.text('করণীয় কাজ ও রিমাইন্ডার'), findsOneWidget);
      },
    );

    testWidgets(
      'ড্যাশবোর্ড কার্ডে ট্যাপ করলে আবেদন ট্যাবে গিয়ে সঠিকভাবে ফিল্টার হয় এবং ০ ফাইল সুন্দরভাবে হ্যান্ডেল করে',
      (tester) async {
        final apps = [
          _makeApp(id: '1', name: 'আবেদন-গ্রাহক', status: 'আবেদন'),
          _makeApp(id: '2', name: 'প্রস্তাব-গ্রাহক', status: 'প্রস্তাব প্রেরণ'),
          _makeApp(id: '3', name: 'শুনানি-গ্রাহক', status: 'শুনানি'),
          _makeApp(id: '4', name: 'মঞ্জুর-গ্রাহক', status: 'মঞ্জুর'),
          _makeApp(id: '5', name: 'সম্পন্ন-গ্রাহক', status: 'সম্পন্ন'),
          _makeApp(id: '6', name: 'নামঞ্জুর-গ্রাহক', status: 'নামঞ্জুর'),
          // অপেক্ষমাণ has 0 files
        ];

        await tester.pumpWidget(_buildTestApp(apps));
        await tester.pumpAndSettle();

        // First put a stale search query on Applications tab to ensure dashboard tap clears it
        await tester.tap(find.text('আবেদন').last);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).first, 'অজানা');
        await tester.pumpAndSettle();
        expect(find.text('মোট দেখানো হচ্ছে: ০ টি ফাইল'), findsOneWidget);

        // Return to Dashboard and tap 'প্রস্তাব'
        await tester.tap(find.text('ড্যাশবোর্ড').last);
        await tester.pumpAndSettle();
        final proposalCard = find.text('প্রস্তাব').last;
        await tester.ensureVisible(proposalCard);
        await tester.pumpAndSettle();
        await tester.tap(proposalCard);
        await tester.pumpAndSettle();

        expect(find.text('মোট দেখানো হচ্ছে: ১ টি ফাইল'), findsOneWidget);
        expect(find.text('প্রস্তাব-গ্রাহক'), findsOneWidget);
        expect(find.text('আবেদন-গ্রাহক'), findsNothing);

        // Return to Dashboard and tap 'চলমান' (should show 4 active: আবেদন, প্রস্তাব প্রেরণ, শুনানি, মঞ্জুর)
        await tester.tap(find.text('ড্যাশবোর্ড').last);
        await tester.pumpAndSettle();
        final ongoingCard = find.text('চলমান').first;
        await tester.ensureVisible(ongoingCard);
        await tester.pumpAndSettle();
        await tester.tap(ongoingCard);
        await tester.pumpAndSettle();

        expect(find.text('মোট দেখানো হচ্ছে: ৪ টি ফাইল'), findsOneWidget);
        expect(find.text('সম্পন্ন-গ্রাহক'), findsNothing);
        expect(find.text('নামঞ্জুর-গ্রাহক'), findsNothing);

        // Return to Dashboard and tap 'অপেক্ষমাণ' (0 files)
        await tester.tap(find.text('ড্যাশবোর্ড').last);
        await tester.pumpAndSettle();
        final waitingCard = find.text('অপেক্ষমাণ').first;
        await tester.ensureVisible(waitingCard);
        await tester.pumpAndSettle();
        await tester.tap(waitingCard);
        await tester.pumpAndSettle();

        expect(find.text('মোট দেখানো হচ্ছে: ০ টি ফাইল'), findsOneWidget);
        expect(
          find.text('"অপেক্ষমাণ" পর্যায়ে কোনো ফাইল নেই'),
          findsOneWidget,
        );

        // Tapping 'সব আবেদন দেখুন' resets filter and shows all 6 files
        await tester.tap(find.text('সব আবেদন দেখুন'));
        await tester.pumpAndSettle();
        expect(find.text('মোট দেখানো হচ্ছে: ৬ টি ফাইল'), findsOneWidget);

        // Verify remaining dashboard cards: আবেদন, শুনানি, মঞ্জুর, সম্পন্ন, নামঞ্জুর
        final remainingCardAssertions = <String, String>{
          'আবেদন': 'আবেদন-গ্রাহক',
          'শুনানি': 'শুনানি-গ্রাহক',
          'মঞ্জুর': 'মঞ্জুর-গ্রাহক',
          'সম্পন্ন': 'সম্পন্ন-গ্রাহক',
          'নামঞ্জুর': 'নামঞ্জুর-গ্রাহক',
        };
        for (final entry in remainingCardAssertions.entries) {
          await tester.tap(find.text('ড্যাশবোর্ড').last);
          await tester.pumpAndSettle();
          final cardFinder = find
              .descendant(
                of: find.byType(DashboardScreen),
                matching: find.text(entry.key),
              )
              .last;
          await tester.ensureVisible(cardFinder);
          await tester.pumpAndSettle();
          await tester.tap(cardFinder);
          await tester.pumpAndSettle();
          expect(find.text('মোট দেখানো হচ্ছে: ১ টি ফাইল'), findsOneWidget);
          expect(find.text(entry.value), findsOneWidget);
        }
      },
    );
  });
}
