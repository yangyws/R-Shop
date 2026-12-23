import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/system_model.dart';
import '../utils/image_helper.dart';
import 'database_service.dart';
import 'image_cache_service.dart';
import 'keep_screen_on_service.dart';
import 'ra_api_service.dart';
import 'thumbnail_index_service.dart';
import 'thumbnail_service.dart';

class CoverPreloadState {
  final bool isRunning;
  final int total;
  final int completed;
  final int succeeded;
  final int failed;

  const CoverPreloadState({
    this.isRunning = false,
    this.total = 0,
    this.completed = 0,
    this.succeeded = 0,
    this.failed = 0,
  });

  double get progress => total > 0 ? completed / total : 0;

  CoverPreloadState copyWith({
    bool? isRunning,
    int? total,
    int? completed,
    int? succeeded,
    int? failed,
  }) {
    return CoverPreloadState(
      isRunning: isRunning ?? this.isRunning,
      total: total ?? this.total,
      completed: completed ?? this.completed,
      succeeded: succeeded ?? this.succeeded,
      failed: failed ?? this.failed,
    );
  }
}

final coverPreloadServiceProvider =
    StateNotifierProvider<CoverPreloadService, CoverPreloadState>((ref) {
  return CoverPreloadService();
});

class CoverPreloadService extends StateNotifier<CoverPreloadState> {
  CoverPreloadService() : super(const CoverPreloadState());

  bool _cancelled = false;
  int _generation = 0;
  ThumbnailIndexService? _indexService;

  Future<void> preloadAll(DatabaseService db, {int phase1Pool = 6, int phase2Pool = 4}) async {
    if (state.isRunning) return;
    final gen = ++_generation;
    state = state.copyWith(isRunning: true, total: 0, completed: 0, succeeded: 0, failed: 0);
    _cancelled = false;

    await KeepScreenOnService.acquire();
    try {
      final rows = await db.getGamesNeedingCovers();
      if (rows.isEmpty) {
        state = const CoverPreloadState();
        return;
      }

      // Split into Phase 1 (has cover_url) and Phase 2 (needs URL resolution)
      final phase1 = <Map<String, dynamic>>[];
      final phase2 = <Map<String, dynamic>>[];
      for (final row in rows) {
        if (row['cover_url'] != null &&
            (row['cover_url'] as String).isNotEmpty) {
          phase1.add(row);
        } else {
          phase2.add(row);
        }
      }

      state = state.copyWith(
        total: rows.length,
        completed: 0,
        succeeded: 0,
        failed: 0,
      );

      // Build system lookup map for Phase 2
      final systemMap = <String, SystemModel>{};
      for (final s in SystemModel.supportedSystems) {
        systemMap[s.id] = s;
      }

      // Phase 1 — Games with cover_url
      await _processPool(
        items: phase1,
        poolSize: phase1Pool,
        generation: gen,
        processItem: (row) => processWithCoverUrl(
          db: db,
          filename: row['filename'] as String,
          coverUrl: row['cover_url'] as String,
        ),
      );

      // Index preload — download system indexes for Phase 2 fuzzy fallback
      if (!_cancelled && gen == _generation && phase2.isNotEmpty) {
        _indexService ??= ThumbnailIndexService();
        final systemIds = <String>{};
        for (final row in phase2) {
          final slug = row['systemSlug'] as String;
          final system = systemMap[slug];
          if (system != null && system.libretroId.isNotEmpty) {
            systemIds.add(system.libretroId);
          }
        }
        // Download indexes in parallel
        await Future.wait(
          systemIds.map((id) => _indexService!.loadIndex(id)),
        );
      }

      // Phase 2 — Games without cover_url (URL resolution + fuzzy fallback)
      if (!_cancelled && gen == _generation) {
        await _processPool(
          items: phase2,
          poolSize: phase2Pool,
          generation: gen,
          processItem: (row) => processWithoutCoverUrl(
            db: db,
            filename: row['filename'] as String,
            systemSlug: row['systemSlug'] as String,
            systemMap: systemMap,
          ),
        );
      }

      if (gen == _generation) {
        state = state.copyWith(isRunning: false);
      }
    } finally {
      _indexService?.dispose();
      _indexService = null;
      await KeepScreenOnService.release();
    }
  }

  Future<void> _processPool({
    required List<Map<String, dynamic>> items,
    required int poolSize,
    required int generation,
    required Future<bool> Function(Map<String, dynamic>) processItem,
  }) async {
    int nextIndex = 0;
    int completed = state.completed;
    int succeeded = state.succeeded;
    int failed = state.failed;
    var lastEmit = DateTime.now();

    Future<void> worker() async {
      while (!_cancelled && _generation == generation) {
        final index = nextIndex++;
        if (index >= items.length) return;

        final ok = await processItem(items[index]);

        // Only update state if this is still the active run
        if (_generation != generation) return;

        completed++;
        if (ok) {
          succeeded++;
        } else {
          failed++;
        }

        final now = DateTime.now();
        if (now.difference(lastEmit) >= const Duration(milliseconds: 250)) {
          lastEmit = now;
          state = state.copyWith(
            completed: completed,
            succeeded: succeeded,
            failed: failed,
          );
        }
      }
    }

    if (items.isEmpty) return;
    final workerCount = poolSize.clamp(1, items.length);
    await Future.wait(List.generate(workerCount, (_) => worker()));

    if (_generation == generation) {
      state = state.copyWith(
        completed: completed,
        succeeded: succeeded,
        failed: failed,
      );
    }
  }

  /// Generates a thumbnail for [url] and persists `has_thumbnail = true` before
  /// reporting completion so pause/resume counts stay accurate.
  Future<bool> _generateAndSaveThumbnail(
    DatabaseService db,
    String filename,
    String url, {
    String? sourcePath,
  }) async {
    if (_cancelled) return false;
    try {
      final result = await ThumbnailService.generateThumbnail(
        url,
        sourcePath: sourcePath,
      );
      if (result.success) {
        await db.updateGameThumbnailData(filename, hasThumbnail: true);
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('Thumbnail generation failed for $filename: $e');
      return false;
    }
  }

  @protected
  @visibleForTesting
  Future<bool> processWithCoverUrl({
    required DatabaseService db,
    required String filename,
    required String coverUrl,
  }) async {
    try {
      if (FailedUrlsCache.instance.hasFailed(coverUrl)) {
        await db.markCoverNotFound(filename);
        return false;
      }

      final file =
          await GameCoverCacheManager.instance.getSingleFile(coverUrl);
      if (!isValidImageFile(file)) {
        await GameCoverCacheManager.instance.removeFile(coverUrl);
        FailedUrlsCache.instance.markFailed(coverUrl);
        await db.markCoverNotFound(filename);
        return false;
      }

      return await _generateAndSaveThumbnail(
        db,
        filename,
        coverUrl,
        sourcePath: file.path,
      );
    } catch (e) {
      debugPrint('Cover preload failed for $filename: $e');
      FailedUrlsCache.instance.markFailed(coverUrl);
      if (e.toString().contains('404')) {
        // Clear dead 404 cover_url so it stops hammering the server and can
        // fall back to Libretro/RA on the next pass.
        try {
          await db.updateGameCover(filename, '');
        } catch (_) {}
      } else {
        try {
          await db.markCoverNotFound(filename);
        } catch (_) {}
      }
      return false;
    }
  }

  static final _dlcPattern = RegExp(r'\(DLC\)', caseSensitive: false);

  @protected
  @visibleForTesting
  Future<bool> processWithoutCoverUrl({
    required DatabaseService db,
    required String filename,
    required String systemSlug,
    required Map<String, SystemModel> systemMap,
  }) async {
    try {
      if (_dlcPattern.hasMatch(filename)) {
        await db.markCoverNotFound(filename);
        return false;
      }

      final system = systemMap[systemSlug];
      if (system == null || system.libretroId.isEmpty) {
        await db.markCoverNotFound(filename);
        return false;
      }

      var urls = ImageHelper.getCoverUrlsForSingle(system, filename);
      if (urls.isEmpty) {
        await db.markCoverNotFound(filename);
        return false;
      }

      final indexService = _indexService;
      if (indexService != null && indexService.hasIndex(system.libretroId)) {
        urls = urls
            .where((u) => indexService.containsUrl(system.libretroId, u))
            .toList();
      } else if (indexService != null && urls.length > 3) {
        // Index unavailable (e.g. MAME 404); cap external attempts per game
        urls = urls.take(3).toList();
      }

      for (final url in urls) {
        if (_cancelled) return false;
        if (FailedUrlsCache.instance.hasFailed(url)) continue;

        try {
          final file =
              await GameCoverCacheManager.instance.getSingleFile(url);
          if (!isValidImageFile(file)) {
            await GameCoverCacheManager.instance.removeFile(url);
            FailedUrlsCache.instance.markFailed(url);
            continue;
          }

          // Found a valid cover — persist URL
          await db.updateGameCover(filename, url);

          return await _generateAndSaveThumbnail(
            db,
            filename,
            url,
            sourcePath: file.path,
          );
        } catch (e) {
          debugPrint('CoverPreload: URL fetch failed for $url: $e');
          FailedUrlsCache.instance.markFailed(url);
          continue;
        }
      }

      // Fuzzy fallback: try matching against system thumbnail index
      final fuzzyResult = await _tryFuzzyMatch(
        db: db,
        filename: filename,
        system: system,
      );
      if (fuzzyResult) return true;

      // Last resort: use RA game icon as cover art
      final raOk = await _tryRaCover(
        db: db,
        filename: filename,
        systemSlug: systemSlug,
      );
      if (raOk) return true;

      // External sources exhausted without finding a cover; mark so future runs skip it
      if (!_cancelled) {
        await db.markCoverNotFound(filename);
      }
      return false;
    } catch (e) {
      debugPrint('Cover URL resolution failed for $filename: $e');
      return false;
    }
  }

  Future<bool> _tryFuzzyMatch({
    required DatabaseService db,
    required String filename,
    required SystemModel system,
  }) async {
    final indexService = _indexService;
    if (indexService == null) return false;

    final match = indexService.findBestMatch(system.libretroId, filename);
    if (match == null) return false;

    final url = ThumbnailIndexService.buildUrl(system.libretroId, match);
    if (FailedUrlsCache.instance.hasFailed(url)) return false;

    try {
      final file = await GameCoverCacheManager.instance.getSingleFile(url);
      if (!isValidImageFile(file)) {
        await GameCoverCacheManager.instance.removeFile(url);
        FailedUrlsCache.instance.markFailed(url);
        return false;
      }

      await db.updateGameCover(filename, url);

      return await _generateAndSaveThumbnail(
        db,
        filename,
        url,
        sourcePath: file.path,
      );
    } catch (e) {
      debugPrint('CoverPreload: fuzzy match fetch failed for $url: $e');
      FailedUrlsCache.instance.markFailed(url);
      return false;
    }
  }

  /// Last-resort fallback: use the RA game icon as cover art.
  Future<bool> _tryRaCover({
    required DatabaseService db,
    required String filename,
    required String systemSlug,
  }) async {
    final imageIcon = await db.getRaImageIconForGame(filename, systemSlug);
    if (imageIcon == null) return false;

    final url = RetroAchievementsService.gameIconUrl(imageIcon);
    if (FailedUrlsCache.instance.hasFailed(url)) return false;

    try {
      final file = await GameCoverCacheManager.instance.getSingleFile(url);
      if (!isValidImageFile(file)) {
        await GameCoverCacheManager.instance.removeFile(url);
        FailedUrlsCache.instance.markFailed(url);
        return false;
      }

      await db.updateGameCover(filename, url);

      return await _generateAndSaveThumbnail(
        db,
        filename,
        url,
        sourcePath: file.path,
      );
    } catch (e) {
      debugPrint('CoverPreload: RA icon fetch failed for $url: $e');
      FailedUrlsCache.instance.markFailed(url);
      return false;
    }
  }

  void cancel() {
    _cancelled = true;
    _generation++;
    if (state.isRunning) {
      state = state.copyWith(isRunning: false);
    }
  }

  @override
  void dispose() {
    _indexService?.dispose();
    super.dispose();
  }
}
