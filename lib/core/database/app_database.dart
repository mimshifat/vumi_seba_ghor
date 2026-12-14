import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/common.dart';
import 'package:sqlite3/sqlite3.dart';

import 'tables/applications_table.dart';
import 'tables/documents_table.dart';
import 'tables/expense_categories_table.dart';
import 'tables/expenses_table.dart';
import 'tables/income_categories_table.dart';
import 'tables/independent_incomes_table.dart';
import 'tables/offices_table.dart';
import 'tables/payments_table.dart';
import 'tables/persons_table.dart';
import 'tables/proposal_print_batch_items_table.dart';
import 'tables/proposal_print_batches_table.dart';
import 'tables/references_table.dart';
import 'tables/shop_settings_table.dart';
import 'tables/status_history_table.dart';
import 'tables/task_attachments_table.dart';
import 'tables/tasks_table.dart';
import 'tables/work_types_table.dart';

import 'daos/application_dao.dart';
import 'daos/category_dao.dart';
import 'daos/finance_dao.dart';
import 'daos/office_dao.dart';
import 'daos/person_dao.dart';
import 'daos/proposal_print_dao.dart';
import 'daos/reference_dao.dart';
import 'daos/shop_settings_dao.dart';
import 'daos/task_dao.dart';

export 'daos/application_dao.dart';
export 'daos/category_dao.dart';
export 'daos/finance_dao.dart';
export 'daos/office_dao.dart';
export 'daos/person_dao.dart';
export 'daos/proposal_print_dao.dart';
export 'daos/reference_dao.dart';
export 'daos/shop_settings_dao.dart';
export 'daos/task_dao.dart';

export 'tables/applications_table.dart';
export 'tables/documents_table.dart';
export 'tables/expense_categories_table.dart';
export 'tables/expenses_table.dart';
export 'tables/income_categories_table.dart';
export 'tables/independent_incomes_table.dart';
export 'tables/offices_table.dart';
export 'tables/payments_table.dart';
export 'tables/persons_table.dart';
export 'tables/proposal_print_batch_items_table.dart';
export 'tables/proposal_print_batches_table.dart';
export 'tables/references_table.dart';
export 'tables/shop_settings_table.dart';
export 'tables/status_history_table.dart';
export 'tables/task_attachments_table.dart';
export 'tables/tasks_table.dart';
export 'tables/work_types_table.dart';

part 'app_database.g.dart';

/// অ্যাপের সম্পূর্ণ ডেটাবেজ স্কিমা ও কানেকশন।
@DriftDatabase(
  tables: [
    Persons,
    References,
    Offices,
    Applications,
    Payments,
    Expenses,
    IndependentIncomes,
    StatusHistory,
    Documents,
    Tasks,
    TaskAttachments,
    WorkTypes,
    ExpenseCategories,
    IncomeCategories,
    ShopSettings,
    ProposalPrintBatches,
    ProposalPrintBatchItems,
  ],
  daos: [
    ApplicationDao,
    FinanceDao,
    PersonDao,
    ReferenceDao,
    TaskDao,
    OfficeDao,
    CategoryDao,
    ShopSettingsDao,
    ProposalPrintDao,
  ],
  include: {
    'unified_transactions_view.drift',
    'integrity_guards.drift',
  },
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  /// অ্যান্ড্রয়েড প্রোডাকশন ডেটাবেজ।
  ///
  /// SQLite ফাইল অ্যাপের ডকুমেন্টস ডিরেক্টরিতে `rojob_bhumi.sqlite` নামে
  /// সংরক্ষিত হয়।
  AppDatabase.open()
      : super(
          driftDatabase(
            name: 'rojob_bhumi',
            native: const DriftNativeOptions(
              setup: _applyPragmas,
            ),
          ),
        );

  /// অ্যাপের প্রোডাকশন SQLite ডাটাবেজ ফাইল অবজেক্ট।
  static Future<File> getDatabaseFile() async {
    final docsDir = await getApplicationDocumentsDirectory();
    return File(p.join(docsDir.path, 'rojob_bhumi.sqlite'));
  }

  /// লাইভ ডেটাবেজ ও সংশ্লিষ্ট WAL এবং SHM ফাইলসমূহ।
  static Future<List<File>> getAllDatabaseFiles() async {
    final file = await getDatabaseFile();
    return [
      file,
      File('${file.path}-wal'),
      File('${file.path}-shm'),
    ];
  }

  /// যদি রিস্টোর চলাকালীন কোনো ক্র্যাশ বা বিদ্যুৎ বিভ্রাটের কারণে
  /// মূল ডেটাবেজ ক্ষতিগ্রস্ত বা খালি হয়, তাহলে প্রাক-রিস্টোর ব্যাকআপ
  /// (`rojob_bhumi_pre_restore.sqlite`) থেকে স্বয়ংক্রিয়ভাবে লাইভ ডেটাবেজ পুনরুদ্ধার করে।
  static Future<bool> checkAndRecoverPreRestoreSnapshot() async {
    try {
      final liveDb = await getDatabaseFile();
      final preRestoreBackup =
          File(p.join(liveDb.parent.path, 'rojob_bhumi_pre_restore.sqlite'));

      if (!preRestoreBackup.existsSync() || preRestoreBackup.lengthSync() == 0) {
        return false;
      }

      bool needsRecovery = false;
      if (!liveDb.existsSync() || liveDb.lengthSync() == 0) {
        needsRecovery = true;
      } else {
        try {
          final testDb = sqlite3.open(liveDb.path, mode: OpenMode.readOnly);
          final res = testDb.select('PRAGMA quick_check;');
          testDb.close();
          if (res.isEmpty || res.first.values.first != 'ok') {
            needsRecovery = true;
          }
        } catch (_) {
          needsRecovery = true;
        }
      }

      if (needsRecovery) {
        final wal = File('${liveDb.path}-wal');
        final shm = File('${liveDb.path}-shm');
        if (wal.existsSync()) wal.deleteSync();
        if (shm.existsSync()) shm.deleteSync();
        preRestoreBackup.copySync(liveDb.path);
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  /// বর্তমান অ্যাপের ডেটাবেজ স্কিমা সংস্করণ
  static const int currentSchemaVersion = 7;

  @override
  int get schemaVersion => currentSchemaVersion;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await _createSchema(m);
        },
        onUpgrade: (Migrator m, int from, int to) async {
          if (from < 2) {
            await m.createTable(proposalPrintBatches);
            await m.createTable(proposalPrintBatchItems);
            for (final index in allSchemaEntities.whereType<Index>()) {
              if (index.entityName.contains('proposal_print_batch') ||
                  index.entityName.contains('proposal_batch')) {
                await m.create(index);
              }
            }
          }
          if (from < 3) {
            final cols =
                await customSelect("PRAGMA table_info('applications')").get();
            final colNames = cols.map((r) => r.read<String>('name')).toSet();
            if (!colNames.contains('portal_phone')) {
              await m.addColumn(applications, applications.portalPhone);
            }
            if (!colNames.contains('portal_password')) {
              await m.addColumn(applications, applications.portalPassword);
            }
          }
          if (from < 4) {
            final existing = await customSelect(
              "SELECT name FROM sqlite_master WHERE type='table' AND name='task_attachments';",
            ).get();
            if (existing.isEmpty) {
              await m.createTable(taskAttachments);
            }
            for (final index in allSchemaEntities.whereType<Index>()) {
              if (index.entityName.contains('task_attachment')) {
                try {
                  await m.create(index);
                } catch (_) {}
              }
            }
          }
          if (from < 5) {
            await customStatement(
              'DROP TRIGGER IF EXISTS applications_snapshot_immutable;',
            );
          }
          if (from < 6) {
            await customStatement(
              'DROP VIEW IF EXISTS unified_transactions_view;',
            );
            await m.create(unifiedTransactionsView);
          }
          if (from < 7) {
            final cols =
                await customSelect("PRAGMA table_info('applications')").get();
            final colNames = cols.map((r) => r.read<String>('name')).toSet();
            if (!colNames.contains('applicant_photo')) {
              await m.addColumn(applications, applications.applicantPhoto);
            }
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
          await customStatement('PRAGMA journal_mode = WAL');
          await customStatement(
            'DROP TRIGGER IF EXISTS applications_snapshot_immutable;',
          );
          if (details.versionNow >= 2) {
            await customStatement(
              "CREATE UNIQUE INDEX IF NOT EXISTS "
              "idx_proposal_batch_items_unique_active "
              "ON proposal_print_batch_items "
              "(application_id, COALESCE(status_history_id, '')) "
              "WHERE deleted_at IS NULL",
            );
          }
        },
      );

  /// স্কিমা তৈরি করে — নির্ভরতার ক্রম অনুযায়ী সাজিয়ে।
  ///
  /// drift-এর জেনারেটর `allSchemaEntities` তালিকায় ট্রিগার ও ভিউকে
  /// টেবিলের **আগে** রাখে, তাই `m.createAll()` সরাসরি ব্যবহার করলে
  /// `CREATE TRIGGER ... ON applications` ব্যর্থ হয় ("no such table:
  /// main.applications")।
  ///
  /// তাই স্কিমা তৈরির ক্রম স্পষ্টভাবে নিয়ন্ত্রণ করা হয়:
  ///   ১. টেবিল,
  ///   ২. ইনডেক্স,
  ///   ৩. ভিউ (যে টেবিলগুলো পড়ে তারা তৈরি হয়ে গেছে),
  ///   ৪. ট্রিগার (যে টেবিলগুলোর উপর প্রয়োগ হয় তারা তৈরি হয়ে গেছে)।
  ///
  /// একই ক্রম `onCreate` ও `onUpgrade` — দুটোতেই ব্যবহৃত হয়, যাতে
  /// ভবিষ্যতের স্কিমা আপগ্রেডও নিরাপদ থাকে।
  Future<void> _createSchema(Migrator m) async {
    final entities = allSchemaEntities.toList();

    // ১. টেবিল — জেনারেটরের ক্রমেই (রেফারেন্স ছাড়া আগে), কারণ SQLite
    // বিদেশী কী রেফারেন্সের জন্য টেবিলের অস্তিত্ব চায় না — শুধু লেখার
    // সময় বাধা দেয়। তাই টেবিলগুলোর মধ্যে ক্রম সমস্যা তৈরি করে না।
    final tables = entities.whereType<TableInfo<Table, Object?>>().toList();

    // ২. ইনডেক্স — টেবিল তৈরি হওয়ার পরেই তৈরি হয়, নইলে "no such table"।
    final indexes = entities.whereType<Index>().toList();

    // ৩. ভিউ — যে টেবিলগুলো পড়ে তারা তৈরি হয়ে গেছে।
    final views = entities.whereType<ViewInfo>().toList();

    // ৪. ট্রিগার — সবশেষে, কারণ ট্রিগার টেবিলের উপর প্রয়োগ হয়।
    final triggers = entities.whereType<Trigger>().toList();

    for (final entity in [
      ...tables,
      ...indexes,
      ...views,
      ...triggers,
    ]) {
      await m.create(entity);
    }
  }

  /// SQLite সংযোগ খোলার সময়ে PRAGMA প্রয়োগ করে।
  ///
  /// `foreign_keys` এবং `journal_mode` প্রতিটি কানেকশনে প্রয়োগ করতে হয়,
  /// তাই এগুলো কানেকশন সেটআপ হুকে চালানো হয়।
  static void _applyPragmas(CommonDatabase db) {
    db.execute('PRAGMA foreign_keys = ON');
    db.execute('PRAGMA journal_mode = WAL');
  }
}
