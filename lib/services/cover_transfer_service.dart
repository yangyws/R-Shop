import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import 'database_service.dart';
import 'keep_screen_on_service.dart';
import 'thumbnail_service.dart';

enum CoverTransferMode { idle, exporting, importing }

class CoverTransferState {
  final CoverTransferMode mode;
  final int total;
  final int processed;
  final int matchedCount;
  final String? outputPath;
  final String? errorMessage;

  const CoverTransferState({
    this.mode = CoverTransferMode.idle,
    this.total = 0,
    this.processed = 0,
    this.matchedCount = 0,
    this.outputPath,
    this.errorMessage,
  });

  bool get isRunning => mode != CoverTransferMode.idle;

  double get progress => total > 0 ? (processed / total).clamp(0.0, 1.0) : 0.0;

  CoverTransferState copyWith({
    CoverTransferMode? mode,
    int? total,
    int? processed,
    int? matchedCount,
    String? outputPath,
    String? errorMessage,
  }) {
    return CoverTransferState(
      mode: mode ?? this.mode,
      total: total ?? this.total,
      processed: processed ?? this.processed,
      matchedCount: matchedCount ?? this.matchedCount,
      outputPath: outputPath ?? this.outputPath,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }
}

final coverTransferServiceProvider =
    StateNotifierProvider<CoverTransferService, CoverTransferState>((ref) {
  return CoverTransferService();
});

class _ExportIsolateArgs {
  final SendPort sendPort;
  final String thumbDirPath;
  final String outputZipPath;
  final List<Map<String, dynamic>> manifestRows;

  const _ExportIsolateArgs({
    required this.sendPort,
    required this.thumbDirPath,
    required this.outputZipPath,
    required this.manifestRows,
  });
}

class _ImportIsolateArgs {
  final SendPort sendPort;
  final String thumbDirPath;
  final String zipPath;

  const _ImportIsolateArgs({
    required this.sendPort,
    required this.thumbDirPath,
    required this.zipPath,
  });
}

class _ManifestEntry {
  final String filename;
  final String systemSlug;
  final String coverUrl;
  final String hash;

  const _ManifestEntry({
    required this.filename,
    required this.systemSlug,
    required this.coverUrl,
    required this.hash,
  });
}

Future<void> _exportWorker(_ExportIsolateArgs args) async {
  File? tempManifestFile;
  final encoder = ZipFileEncoder();
  try {
    final thumbDir = Directory(args.thumbDirPath);
    if (!thumbDir.existsSync()) {
      args.sendPort.send({'type': 'done', 'count': 0});
      return;
    }

    final jpgFiles = <File>[];
    for (final entity in thumbDir.listSync()) {
      if (entity is File && entity.path.endsWith('.jpg') && entity.lengthSync() > 0) {
        jpgFiles.add(entity);
      }
    }

    final total = jpgFiles.length;
    args.sendPort.send({'type': 'progress', 'processed': 0, 'total': total});

    if (total == 0) {
      args.sendPort.send({'type': 'done', 'count': 0});
      return;
    }

    // Build manifest.jsonl in temp file so it streams cleanly without large RAM spikes
    final tempDir = Directory.systemTemp;
    tempManifestFile = File(
      p.join(tempDir.path, 'r_shop_manifest_${DateTime.now().microsecondsSinceEpoch}.jsonl'),
    );
    final sink = tempManifestFile.openWrite();
    for (final row in args.manifestRows) {
      final url = row['cover_url'] as String?;
      final filename = row['filename'] as String?;
      final systemSlug = row['systemSlug'] as String?;
      if (url == null || url.isEmpty || filename == null || systemSlug == null) continue;
      final hash = sha1.convert(utf8.encode(url)).toString();
      sink.writeln(jsonEncode({
        'f': filename,
        's': systemSlug,
        'u': url,
        'h': hash,
      }));
    }
    await sink.flush();
    await sink.close();

    final outFile = File(args.outputZipPath);
    if (!outFile.parent.existsSync()) {
      outFile.parent.createSync(recursive: true);
    }

    encoder.create(args.outputZipPath, level: ZipFileEncoder.STORE);
    await encoder.addFile(tempManifestFile, 'manifest.jsonl');

    var processed = 0;
    for (final file in jpgFiles) {
      final name = p.basename(file.path);
      await encoder.addFile(file, 'thumbnails/$name', ZipFileEncoder.STORE);
      processed++;
      if (processed % 50 == 0 || processed == total) {
        args.sendPort.send({'type': 'progress', 'processed': processed, 'total': total});
      }
    }

    encoder.close();
    args.sendPort.send({'type': 'done', 'count': processed});
  } catch (e) {
    try {
      encoder.close();
    } catch (_) {}
    args.sendPort.send({'type': 'error', 'message': e.toString()});
  } finally {
    try {
      if (tempManifestFile != null && tempManifestFile.existsSync()) {
        tempManifestFile.deleteSync();
      }
    } catch (_) {}
  }
}

Future<void> _importWorker(_ImportIsolateArgs args) async {
  InputFileStream? input;
  try {
    final thumbDir = Directory(args.thumbDirPath);
    if (!thumbDir.existsSync()) {
      thumbDir.createSync(recursive: true);
    }

    input = InputFileStream(args.zipPath);
    final archive = ZipDecoder().decodeBuffer(input);

    final thumbEntries = <ArchiveFile>[];
    ArchiveFile? manifestFile;

    for (final file in archive.files) {
      if (!file.isFile) continue;
      if (file.name == 'manifest.jsonl') {
        manifestFile = file;
      } else if (file.name.startsWith('thumbnails/') && file.name.endsWith('.jpg')) {
        final base = p.basename(file.name);
        if (base.isNotEmpty && !base.contains('..') && !base.contains('/') && !base.contains('\\')) {
          thumbEntries.add(file);
        }
      }
    }

    final total = thumbEntries.length;
    args.sendPort.send({'type': 'progress', 'processed': 0, 'total': total});

    var processed = 0;
    for (final entry in thumbEntries) {
      final base = p.basename(entry.name);
      final outPath = p.join(args.thumbDirPath, base);
      final out = OutputFileStream(outPath);
      try {
        entry.writeContent(out);
      } finally {
        await out.close();
      }
      processed++;
      if (processed % 50 == 0 || processed == total) {
        args.sendPort.send({'type': 'progress', 'processed': processed, 'total': total});
      }
    }

    final manifestLines = <String>[];
    if (manifestFile != null) {
      final content = utf8.decode(manifestFile.content as List<int>, allowMalformed: true);
      for (final line in const LineSplitter().convert(content)) {
        if (line.trim().isNotEmpty) {
          manifestLines.add(line);
        }
      }
    }

    args.sendPort.send({
      'type': 'done',
      'count': processed,
      'manifestLines': manifestLines,
    });
  } catch (e) {
    args.sendPort.send({'type': 'error', 'message': e.toString()});
  } finally {
    try {
      await input?.close();
    } catch (_) {}
  }
}

class CoverTransferService extends StateNotifier<CoverTransferState> {
  CoverTransferService() : super(const CoverTransferState());

  Future<bool> exportCovers(
    DatabaseService db, {
    required String outputZipPath,
    String? thumbDirPathOverride,
  }) async {
    if (state.isRunning) return false;
    final thumbDirPath = thumbDirPathOverride ?? ThumbnailService.thumbnailDirPath;
    if (thumbDirPath == null) {
      state = const CoverTransferState(errorMessage: 'Thumbnail directory unavailable');
      return false;
    }

    state = const CoverTransferState(mode: CoverTransferMode.exporting);
    await KeepScreenOnService.acquire();

    final receivePort = ReceivePort();
    Isolate? isolate;
    try {
      final manifestRows = await db.getGamesWithThumbnails();
      final completer = Completer<bool>();

      receivePort.listen((message) {
        if (message is! Map) return;
        final type = message['type'];
        if (type == 'progress') {
          state = state.copyWith(
            processed: message['processed'] as int,
            total: message['total'] as int,
          );
        } else if (type == 'done') {
          final count = message['count'] as int;
          state = CoverTransferState(
            total: count,
            processed: count,
            outputPath: outputZipPath,
          );
          if (!completer.isCompleted) completer.complete(true);
        } else if (type == 'error') {
          state = CoverTransferState(
            errorMessage: message['message'] as String?,
          );
          if (!completer.isCompleted) completer.complete(false);
        }
      });

      isolate = await Isolate.spawn(
        _exportWorker,
        _ExportIsolateArgs(
          sendPort: receivePort.sendPort,
          thumbDirPath: thumbDirPath,
          outputZipPath: outputZipPath,
          manifestRows: manifestRows,
        ),
      );

      return await completer.future;
    } catch (e) {
      state = CoverTransferState(
        errorMessage: e.toString(),
      );
      return false;
    } finally {
      receivePort.close();
      isolate?.kill(priority: Isolate.immediate);
      await KeepScreenOnService.release();
    }
  }

  Future<bool> importCovers(
    DatabaseService db, {
    required String zipPath,
    String? thumbDirPathOverride,
  }) async {
    if (state.isRunning) return false;
    final thumbDirPath = thumbDirPathOverride ?? ThumbnailService.thumbnailDirPath;
    if (thumbDirPath == null) {
      state = const CoverTransferState(errorMessage: 'Thumbnail directory unavailable');
      return false;
    }

    state = const CoverTransferState(mode: CoverTransferMode.importing);
    await KeepScreenOnService.acquire();

    final receivePort = ReceivePort();
    Isolate? isolate;
    try {
      final completer = Completer<Map<String, dynamic>?>();

      receivePort.listen((message) {
        if (message is! Map) return;
        final type = message['type'];
        if (type == 'progress') {
          state = state.copyWith(
            processed: message['processed'] as int,
            total: message['total'] as int,
          );
        } else if (type == 'done') {
          if (!completer.isCompleted) {
            completer.complete(Map<String, dynamic>.from(message));
          }
        } else if (type == 'error') {
          state = CoverTransferState(
            errorMessage: message['message'] as String?,
          );
          if (!completer.isCompleted) completer.complete(null);
        }
      });

      isolate = await Isolate.spawn(
        _importWorker,
        _ImportIsolateArgs(
          sendPort: receivePort.sendPort,
          thumbDirPath: thumbDirPath,
          zipPath: zipPath,
        ),
      );

      final result = await completer.future;
      if (result == null) return false;

      final extractedCount = result['count'] as int;
      final manifestLines = (result['manifestLines'] as List).cast<String>();

      final manifestByKey = <(String, String), _ManifestEntry>{};
      for (final line in manifestLines) {
        try {
          final json = jsonDecode(line) as Map<String, dynamic>;
          final f = json['f'] as String?;
          final s = json['s'] as String?;
          final u = json['u'] as String?;
          final h = json['h'] as String?;
          if (f != null && s != null && u != null && h != null) {
            manifestByKey[(f, s)] = _ManifestEntry(
              filename: f,
              systemSlug: s,
              coverUrl: u,
              hash: h,
            );
          }
        } catch (_) {}
      }

      // Match imported thumbnails with games in local DB
      final pendingGames = await db.getGamesNeedingCovers();
      final matchedHasThumbOnly = <String>[];
      final matchedWithCoverUrl = <({String filename, String coverUrl})>[];

      for (final row in pendingGames) {
        final filename = row['filename'] as String;
        final systemSlug = row['systemSlug'] as String;
        final localCoverUrl = row['cover_url'] as String?;

        // 1. Direct match by local cover_url SHA1
        if (localCoverUrl != null && localCoverUrl.isNotEmpty) {
          final localHash = sha1.convert(utf8.encode(localCoverUrl)).toString();
          final localThumbFile = File(p.join(thumbDirPath, '$localHash.jpg'));
          if (localThumbFile.existsSync() && localThumbFile.lengthSync() > 0) {
            matchedHasThumbOnly.add(filename);
            continue;
          }
        }

        // 2. Fallback match by (filename, systemSlug) in manifest.jsonl
        final entry = manifestByKey[(filename, systemSlug)];
        if (entry != null) {
          final importedFile = File(p.join(thumbDirPath, '${entry.hash}.jpg'));
          if (importedFile.existsSync() && importedFile.lengthSync() > 0) {
            if (localCoverUrl != null && localCoverUrl.isNotEmpty) {
              // Remap thumbnail file to match local cover_url's SHA1
              final targetHash = sha1.convert(utf8.encode(localCoverUrl)).toString();
              final targetFile = File(p.join(thumbDirPath, '$targetHash.jpg'));
              if (!targetFile.existsSync()) {
                importedFile.copySync(targetFile.path);
              }
              matchedHasThumbOnly.add(filename);
            } else {
              // Local cover_url is empty — adopt manifest cover_url (hash matches directly)
              matchedWithCoverUrl.add((filename: filename, coverUrl: entry.coverUrl));
            }
          }
        }
      }

      if (matchedHasThumbOnly.isNotEmpty) {
        await db.batchUpdateThumbnailData(matchedHasThumbOnly, hasThumbnail: true);
      }
      if (matchedWithCoverUrl.isNotEmpty) {
        await db.batchUpdateGamesCoverAndThumbnail(matchedWithCoverUrl);
      }

      final totalMatched = matchedHasThumbOnly.length + matchedWithCoverUrl.length;
      state = CoverTransferState(
        total: extractedCount,
        processed: extractedCount,
        matchedCount: totalMatched,
      );
      return true;
    } catch (e) {
      state = CoverTransferState(
        errorMessage: e.toString(),
      );
      return false;
    } finally {
      receivePort.close();
      isolate?.kill(priority: Isolate.immediate);
      await KeepScreenOnService.release();
    }
  }
}
