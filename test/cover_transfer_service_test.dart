import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:retro_eshop/services/cover_transfer_service.dart';
import 'package:retro_eshop/services/database_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory tempDir;
  late Directory sourceThumbDir;
  late Directory targetThumbDir;
  late Database db;
  late DatabaseService dbService;

  String hashUrl(String url) => sha1.convert(utf8.encode(url)).toString();

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('cover_transfer_test_');
    sourceThumbDir = Directory(p.join(tempDir.path, 'src_thumbs'))..createSync();
    targetThumbDir = Directory(p.join(tempDir.path, 'dst_thumbs'))..createSync();

    DatabaseService.resetForTesting();
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE games (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              systemSlug TEXT NOT NULL,
              filename TEXT NOT NULL,
              displayName TEXT NOT NULL,
              url TEXT NOT NULL,
              region TEXT,
              cover_url TEXT,
              provider_config TEXT,
              thumb_hash TEXT,
              has_thumbnail INTEGER NOT NULL DEFAULT 0,
              cover_not_found_at INTEGER NOT NULL DEFAULT 0,
              is_folder INTEGER NOT NULL DEFAULT 0
            )
          ''');
        },
      ),
    );
    DatabaseService.testDatabase = db;
    dbService = DatabaseService();
  });

  tearDown(() async {
    DatabaseService.resetForTesting();
    await db.close();
    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  Future<void> insertGame({
    required String filename,
    required String systemSlug,
    required String? coverUrl,
    required bool hasThumbnail,
  }) async {
    final db = await dbService.database;
    await db.insert('games', {
      'systemSlug': systemSlug,
      'filename': filename,
      'displayName': filename,
      'url': 'http://example.com/$filename',
      'cover_url': coverUrl,
      'has_thumbnail': hasThumbnail ? 1 : 0,
    });
  }

  test('exportCovers and importCovers restore matching, remapped, and empty-url covers', () async {
    const urlA = 'http://192.168.0.20:9080/api/minerva/cover?name=A.zip';
    const urlB = 'http://192.168.0.20:9080/api/minerva/cover?name=B.zip';
    const urlC = 'http://192.168.0.20:9080/api/minerva/cover?name=C.zip';

    // Create fake JPEG bytes for exported thumbnails
    File(p.join(sourceThumbDir.path, '${hashUrl(urlA)}.jpg'))
        .writeAsBytesSync([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3]);
    File(p.join(sourceThumbDir.path, '${hashUrl(urlB)}.jpg'))
        .writeAsBytesSync([0xFF, 0xD8, 0xFF, 0xE0, 4, 5, 6]);
    File(p.join(sourceThumbDir.path, '${hashUrl(urlC)}.jpg'))
        .writeAsBytesSync([0xFF, 0xD8, 0xFF, 0xE0, 7, 8, 9]);

    await insertGame(filename: 'A.zip', systemSlug: 'gba', coverUrl: urlA, hasThumbnail: true);
    await insertGame(filename: 'B.zip', systemSlug: 'gba', coverUrl: urlB, hasThumbnail: true);
    await insertGame(filename: 'C.zip', systemSlug: 'snes', coverUrl: urlC, hasThumbnail: true);

    final svc = CoverTransferService();
    final zipPath = p.join(tempDir.path, 'backup.zip');

    final exported = await svc.exportCovers(
      dbService,
      outputZipPath: zipPath,
      thumbDirPathOverride: sourceThumbDir.path,
    );
    expect(exported, isTrue);
    expect(File(zipPath).existsSync(), isTrue);
    expect(svc.state.total, 3);
    expect(svc.state.processed, 3);

    // Simulate a new device DB:
    // - A.zip has the exact same cover_url
    // - B.zip has a different RomM host IP in cover_url (needs remapping via manifest)
    // - C.zip has empty cover_url (adopts manifest cover_url)
    final db = await dbService.database;
    await db.delete('games');
    const urlBNewHost = 'http://10.0.0.5:9080/api/minerva/cover?name=B.zip';
    await insertGame(filename: 'A.zip', systemSlug: 'gba', coverUrl: urlA, hasThumbnail: false);
    await insertGame(filename: 'B.zip', systemSlug: 'gba', coverUrl: urlBNewHost, hasThumbnail: false);
    await insertGame(filename: 'C.zip', systemSlug: 'snes', coverUrl: '', hasThumbnail: false);

    final imported = await svc.importCovers(
      dbService,
      zipPath: zipPath,
      thumbDirPathOverride: targetThumbDir.path,
    );
    expect(imported, isTrue);
    expect(svc.state.total, 3);
    expect(svc.state.matchedCount, 3);

    // Verify all 3 games now have has_thumbnail = 1
    final pending = await dbService.getGamesNeedingCovers();
    expect(pending, isEmpty);

    // Verify B.zip's thumbnail was copied to the new host URL's hash
    expect(File(p.join(targetThumbDir.path, '${hashUrl(urlBNewHost)}.jpg')).existsSync(), isTrue);

    // Verify C.zip adopted manifest cover_url
    final cRows = await db.query('games', where: 'filename = ?', whereArgs: ['C.zip']);
    expect(cRows.first['cover_url'], urlC);
    expect(cRows.first['has_thumbnail'], 1);
  });
}
