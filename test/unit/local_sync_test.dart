import 'dart:convert';
import 'dart:io';

import 'package:bhumi_kajer_hisab/core/database/app_database.dart';
import 'package:bhumi_kajer_hisab/core/database/database_seeder.dart';
import 'package:bhumi_kajer_hisab/features/backup/data/datasources/telegram_config_store.dart';
import 'package:bhumi_kajer_hisab/features/backup/data/repositories/backup_repository.dart';
import 'package:bhumi_kajer_hisab/features/sync/data/services/sync_client_service.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bhumi_kajer_hisab/features/sync/domain/models/sync_device_info.dart';
import 'package:bhumi_kajer_hisab/features/sync/domain/models/sync_result.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  group('Local Sync Models & Discovery Beacons', () {
    test('SyncDeviceInfo serialization and deserialization works accurately', () {
      final now = DateTime.now();
      final device = SyncDeviceInfo(
        ip: '192.168.0.105',
        port: 8765,
        deviceName: 'রজব কম্পিউটার',
        pin: '1234',
        os: 'windows',
        lastSeen: now,
      );

      final json = device.toJson();
      final reconstituted = SyncDeviceInfo.fromJson(json);

      expect(reconstituted.ip, '192.168.0.105');
      expect(reconstituted.port, 8765);
      expect(reconstituted.deviceName, 'রজব কম্পিউটার');
      expect(reconstituted.pin, '1234');
      expect(reconstituted.os, 'windows');
      expect(reconstituted.lastSeen.millisecondsSinceEpoch, now.millisecondsSinceEpoch);
    });

    test('SyncDeviceInfo beacon message encoding and decoding', () {
      final device = SyncDeviceInfo(
        ip: '192.168.1.50',
        port: 8765,
        deviceName: 'দোকানের ল্যাপটপ',
        pin: '8899',
        os: 'windows',
        lastSeen: DateTime.now(),
      );

      final beacon = device.toBeaconMessage();
      final parsed = SyncDeviceInfo.fromBeaconMessage(beacon);

      expect(parsed, isNotNull);
      expect(parsed!.ip, '192.168.1.50');
      expect(parsed.deviceName, 'দোকানের ল্যাপটপ');
      expect(parsed.pin, '8899');
    });

    test('SyncResult handles success and failure states properly', () {
      final success = SyncResult.success(bytesTransferred: 2048);
      expect(success.isSuccess, isTrue);
      expect(success.bytesTransferred, 2048);

      final failure = SyncResult.failure('সংযোগ ব্যর্থ হয়েছে');
      expect(failure.isSuccess, isFalse);
      expect(failure.message, 'সংযোগ ব্যর্থ হয়েছে');
    });

    test('কম্পিউটারে পাঠালে (SyncClientService.sendDataToPc) প্রোফাইল ছবি অক্ষত থাকে', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final tempDir = Directory.systemTemp.createTempSync('rojob_sync_photo_test_');
      final liveDbFile = File('${tempDir.path}/rojob_bhumi.sqlite');
      final db = AppDatabase(NativeDatabase(liveDbFile));
      final configStore = TelegramConfigStore.createForTesting(
        File('${tempDir.path}/tg_config.json'),
      );
      final backupRepo = BackupRepository(db, configStore: configStore);
      final receivedSyncFile = File('${tempDir.path}/received_sync.db');

      const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathProviderChannel, (call) async {
        return tempDir.path;
      });
      final previousHttpOverrides = HttpOverrides.current;
      HttpOverrides.global = null;

      HttpServer? server;
      try {
        await DatabaseSeeder.seed(db);
        final apps = await db.select(db.applications).get();
        final appId = apps.first.id;
        final samplePhoto = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 11, 22, 33]);
        await db.applicationDao.updateApplicantPhoto(appId, samplePhoto);

        server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        server.listen((request) async {
          if (request.uri.path == '/health') {
            request.response.statusCode = HttpStatus.ok;
            request.response.write(jsonEncode({'status': 'ready'}));
            await request.response.close();
          } else if (request.uri.path == '/sync-push' && request.method == 'POST') {
            final sink = receivedSyncFile.openWrite();
            await for (final chunk in request) {
              sink.add(chunk);
            }
            await sink.flush();
            await sink.close();
            request.response.statusCode = HttpStatus.ok;
            request.response.write(jsonEncode({'success': true}));
            await request.response.close();
          } else {
            request.response.statusCode = HttpStatus.notFound;
            await request.response.close();
          }
        });

        final client = SyncClientService(backupRepo);
        final res = await client.sendDataToPc(
          ip: '127.0.0.1',
          port: server.port,
          pin: '1234',
        );

        expect(res.isSuccess, isTrue);
        expect(receivedSyncFile.existsSync(), isTrue);

        final receivedSqlite =
            sqlite3.open(receivedSyncFile.path, mode: OpenMode.readOnly);
        final row = receivedSqlite
            .select("SELECT applicant_photo FROM applications WHERE id = '$appId';")
            .first;
        expect(row['applicant_photo'], equals(samplePhoto));
        receivedSqlite.close();
      } finally {
        HttpOverrides.global = previousHttpOverrides;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(pathProviderChannel, null);
        await server?.close(force: true);
        await db.close();
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      }
    });
  });
}
