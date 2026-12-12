import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:retro_eshop/models/config/provider_config.dart';
import 'package:retro_eshop/models/download_item.dart';
import 'package:retro_eshop/models/game_item.dart';
import 'package:retro_eshop/models/system_model.dart';
import 'package:retro_eshop/services/download_service.dart';
import 'package:retro_eshop/services/native_smb_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // ─── DownloadProgress model ─────────────────────────────

  group('DownloadProgress', () {
    test('displayText shows percentage when totalBytes known', () {
      final p = DownloadProgress(
        status: DownloadStatus.downloading,
        progress: 0.5,
        receivedBytes: 500,
        totalBytes: 1000,
      );
      expect(p.displayText, '50%');
    });

    test('displayText shows MB when totalBytes unknown', () {
      final p = DownloadProgress(
        status: DownloadStatus.downloading,
        receivedBytes: 5 * 1024 * 1024, // 5 MB
      );
      expect(p.displayText, '5.0 MB');
    });

    test('displayText for extracting with no progress', () {
      final p = DownloadProgress(
        status: DownloadStatus.extracting,
      );
      expect(p.displayText, 'Extracting...');
    });

    test('displayText for extracting at 100% shows Extracting...', () {
      final p = DownloadProgress(
        status: DownloadStatus.extracting,
        progress: 1.0,
      );
      expect(p.displayText, 'Extracting...');
    });

    test('displayText for extracting with mid-progress shows percentage', () {
      final p = DownloadProgress(
        status: DownloadStatus.extracting,
        progress: 0.42,
      );
      expect(p.displayText, 'Extracting 42%');
    });

    test('displayText for moving', () {
      final p = DownloadProgress(status: DownloadStatus.moving);
      expect(p.displayText, 'Moving...');
    });

    test('displayText for error', () {
      final p = DownloadProgress(
        status: DownloadStatus.error,
        error: 'Something failed',
      );
      expect(p.displayText, 'Error');
    });

    test('displayText for cancelled', () {
      final p = DownloadProgress(status: DownloadStatus.cancelled);
      expect(p.displayText, 'Cancelled');
    });

    test('speedText returns null when no speed', () {
      final p = DownloadProgress(status: DownloadStatus.downloading);
      expect(p.speedText, isNull);
    });

    test('speedText returns KB/s for low speeds', () {
      final p = DownloadProgress(
        status: DownloadStatus.downloading,
        downloadSpeed: 512,
      );
      expect(p.speedText, '512 KB/s');
    });

    test('speedText returns MB/s for high speeds', () {
      final p = DownloadProgress(
        status: DownloadStatus.downloading,
        downloadSpeed: 2048,
      );
      expect(p.speedText, '2.0 MB/s');
    });

    test('speedText returns null for zero speed', () {
      final p = DownloadProgress(
        status: DownloadStatus.downloading,
        downloadSpeed: 0,
      );
      expect(p.speedText, isNull);
    });

    test('speedText returns null for negative speed', () {
      final p = DownloadProgress(
        status: DownloadStatus.downloading,
        downloadSpeed: -10,
      );
      expect(p.speedText, isNull);
    });
  });

  // ─── DownloadService state management ───────────────────

  group('DownloadService', () {
    late DownloadService service;

    setUp(() {
      service = DownloadService(NativeSmbService());
    });

    tearDown(() {
      service.dispose();
    });

    test('isDownloadInProgress is false initially', () {
      expect(service.isDownloadInProgress, isFalse);
    });

    test('currentTempFilePath is null initially', () {
      expect(service.currentTempFilePath, isNull);
    });

    test('reset clears state', () {
      service.reset();
      expect(service.isDownloadInProgress, isFalse);
      expect(service.currentTempFilePath, isNull);
    });

    test('cancelDownload is safe to call when idle', () async {
      // Should not throw
      await service.cancelDownload();
      expect(service.isDownloadInProgress, isFalse);
    });

    test('cancelDownload with preserveTempFile is safe when idle', () async {
      await service.cancelDownload(preserveTempFile: true);
      expect(service.isDownloadInProgress, isFalse);
    });

    test('dispose is safe to call multiple times', () {
      service.dispose();
      service.dispose();
    });
  });

  // ─── Orphan temp file cleanup ───────────────────────────

  group('cleanOrphanedTempFiles', () {
    test('does not throw on empty temp dir', () async {
      // Should complete without error
      await DownloadService.cleanOrphanedTempFiles();
    });
  });

  // ─── DownloadStatus enum ────────────────────────────────

  group('DownloadStatus', () {
    test('has all expected values', () {
      expect(DownloadStatus.values, containsAll([
        DownloadStatus.queued,
        DownloadStatus.downloading,
        DownloadStatus.extracting,
        DownloadStatus.moving,
        DownloadStatus.completed,
        DownloadStatus.error,
        DownloadStatus.cancelled,
      ]));
    });
  });

  // ─── Edge cases for displayText ─────────────────────────

  group('DownloadProgress edge cases', () {
    test('downloading with zero totalBytes shows MB format', () {
      final p = DownloadProgress(
        status: DownloadStatus.downloading,
        totalBytes: 0,
      );
      expect(p.displayText, '0.0 MB');
    });

    test('downloading at exactly 100% shows 100%', () {
      final p = DownloadProgress(
        status: DownloadStatus.downloading,
        progress: 1.0,
        receivedBytes: 1000,
        totalBytes: 1000,
      );
      expect(p.displayText, '100%');
    });

    test('progress slightly above 0 rounds correctly', () {
      final p = DownloadProgress(
        status: DownloadStatus.downloading,
        progress: 0.004,
        receivedBytes: 4,
        totalBytes: 1000,
      );
      expect(p.displayText, '0%');
    });

    test('speedText at exactly 1024 KB/s shows 1.0 MB/s', () {
      final p = DownloadProgress(
        status: DownloadStatus.downloading,
        downloadSpeed: 1024,
      );
      expect(p.speedText, '1.0 MB/s');
    });

    test('speedText just under 1024 shows KB/s', () {
      final p = DownloadProgress(
        status: DownloadStatus.downloading,
        downloadSpeed: 1023,
      );
      expect(p.speedText, '1023 KB/s');
    });
  });

  group('Minerva BT fallback', () {
    late Duration originalPollInterval;
    late Directory tempRoot;
    HttpOverrides? previousHttpOverrides;

    setUp(() async {
      previousHttpOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      originalPollInterval = DownloadService.minervaPollInterval;
      DownloadService.minervaPollInterval = const Duration(milliseconds: 10);
      tempRoot = await Directory.systemTemp.createTemp('rshop_minerva_test_');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (call) async => tempRoot.path,
      );
    });

    tearDown(() async {
      HttpOverrides.global = previousHttpOverrides;
      DownloadService.minervaPollInterval = originalPollInterval;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        null,
      );
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    const testSystem = SystemModel(
      id: 'snes',
      name: 'SNES',
      manufacturer: 'Nintendo',
      releaseYear: 1990,
      romExtensions: ['.sfc'],
      accentColor: Colors.purple,
    );

    test('triggers Minerva BT on 404, polls tasks, and downloads ROM', () async {
      var minervaReady = false;
      var pollCount = 0;
      String? authSeen;

      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      server.listen((req) async {
        final path = req.uri.path;
        if (req.method == 'GET' && path == '/api/roms/42/content/game.sfc') {
          if (!minervaReady) {
            req.response.statusCode = 404;
            await req.response.close();
          } else {
            req.response.statusCode = 200;
            req.response.add(utf8.encode('ROMDATA'));
            await req.response.close();
          }
        } else if (req.method == 'POST' && path == '/api/minerva/download-rom/42') {
          authSeen = req.headers.value('authorization');
          req.response.statusCode = 200;
          req.response.write(jsonEncode({'gid': 'g1', 'status': 'downloading'}));
          await req.response.close();
        } else if (req.method == 'GET' && path == '/api/minerva/tasks') {
          pollCount++;
          if (pollCount == 1) {
            req.response.statusCode = 200;
            req.response.write(jsonEncode({
              'aria2_connected': true,
              'tasks': [
                {
                  'gid': 'g1',
                  'rom_id': 42,
                  'status': 'downloading',
                  'total_length': 1000,
                  'completed_length': 500,
                  'download_speed': 204800,
                }
              ],
            }));
          } else {
            minervaReady = true;
            req.response.statusCode = 200;
            req.response.write(jsonEncode({
              'aria2_connected': true,
              'tasks': [
                {
                  'gid': 'g1',
                  'rom_id': 42,
                  'status': 'completed',
                  'total_length': 1000,
                  'completed_length': 1000,
                  'download_speed': 0,
                }
              ],
            }));
          }
          await req.response.close();
        } else {
          req.response.statusCode = 404;
          await req.response.close();
        }
      });

      final baseUrl = 'http://127.0.0.1:${server.port}';
      final targetDir = Directory('${tempRoot.path}/roms/snes');
      await targetDir.create(recursive: true);

      final game = GameItem(
        filename: 'game.sfc',
        displayName: 'Game',
        url: '$baseUrl/api/roms/42/content/game.sfc',
        providerConfig: ProviderConfig(
          type: ProviderType.romm,
          priority: 1,
          url: baseUrl,
          platformId: 1,
          auth: const AuthConfig(clientToken: 'tok123'),
        ),
      );

      final svc = DownloadService(NativeSmbService());
      addTearDown(svc.dispose);
      final events = await svc
          .downloadGameStream(game, targetDir.path, testSystem)
          .toList();

      expect(authSeen, 'Bearer tok123');
      expect(pollCount, 2);
      expect(events.any((e) => e.status == DownloadStatus.completed), isTrue);
      final outFile = File('${targetDir.path}/game.sfc');
      expect(await outFile.exists(), isTrue);
      expect(await outFile.readAsString(), 'ROMDATA');
    });

    test('emits error when server returns 404 for Minerva endpoint', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      server.listen((req) async {
        req.response.statusCode = 404;
        await req.response.close();
      });

      final baseUrl = 'http://127.0.0.1:${server.port}';
      final targetDir = Directory('${tempRoot.path}/roms/snes');
      await targetDir.create(recursive: true);

      final game = GameItem(
        filename: 'game.sfc',
        displayName: 'Game',
        url: '$baseUrl/api/roms/99/content/game.sfc',
        providerConfig: ProviderConfig(
          type: ProviderType.romm,
          priority: 1,
          url: baseUrl,
          platformId: 1,
        ),
      );

      final svc = DownloadService(NativeSmbService());
      addTearDown(svc.dispose);
      final events = await svc
          .downloadGameStream(game, targetDir.path, testSystem)
          .toList();

      expect(events.last.status, DownloadStatus.error);
    });
  });
}
