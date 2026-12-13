import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/config/provider_config.dart';
import '../../models/config/system_config.dart';
import '../../models/game_item.dart';
import '../../models/game_metadata_info.dart';
import '../../utils/game_metadata.dart';
import '../database_service.dart';
import '../download_handle.dart';
import '../http_endpoint_failover.dart';
import '../romm_api_service.dart';
import '../source_provider.dart';
import '../storage_service.dart';

export '../../models/game_metadata_info.dart' show SiblingInfo;

class RommProvider implements SourceProvider {
  @override
  final ProviderConfig config;

  final RommApiService _api;

  RommProvider(this.config, {RommApiService? api})
      : _api = api ?? RommApiService(primaryUrl: config.url, fallbackUrls: config.fallbackUrls);

  String get _baseUrl {
    final url = config.url;
    if (url == null || url.isEmpty) {
      throw StateError('RomM provider requires a URL');
    }
    return url;
  }

  AuthConfig? get _auth => config.auth;

  Map<String, String> get _authHeaders {
    final auth = _auth;
    if (auth == null) return {};

    // RomM 4.8+ Client API Token (preferred — granular scopes, revocable).
    if (auth.clientToken != null && auth.clientToken!.isNotEmpty) {
      return {'Authorization': 'Bearer ${auth.clientToken}'};
    }
    if (auth.apiKey != null && auth.apiKey!.isNotEmpty) {
      return {'Authorization': 'Bearer ${auth.apiKey}'};
    }
    if (auth.user != null && auth.user!.isNotEmpty) {
      final credentials = base64Encode(
        utf8.encode('${auth.user}:${auth.pass ?? ''}'),
      );
      return {'Authorization': 'Basic $credentials'};
    }
    return {};
  }

  @override
  Future<List<GameItem>> fetchGames(SystemConfig system) async {
    final platformId = config.platformId;
    if (platformId == null) {
      throw StateError('RomM provider requires a platformId');
    }

    final roms = await _api.fetchRoms(_baseUrl, platformId, auth: _auth);
    List<String> titleLangOrder = StorageService.defaultTitleLanguageOrder;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(StorageService.titleLanguagePriorityKey);
      if (saved != null && saved.isNotEmpty) {
        titleLangOrder = saved;
      }
    } catch (_) {
      // Ignore in unit tests without SharedPreferences binding
    }
    final games = <GameItem>[];
    final metadata = <GameMetadataInfo>[];
    final now = DateTime.now().millisecondsSinceEpoch;

    // Language-independent grouping:
    // 1. Authoritative RomM metadata IDs (igdb / ss / moby / ra / siblings)
    // 2. Union-Find over normalized baseName + alternativeNames so cross-region
    //    titles (e.g. Rockman <-> Mega Man) merge regardless of display language.
    final baseNames = List<String>.filled(roms.length, '');
    final parent = List<int>.generate(roms.length, (i) => i);
    int find(int x) {
      while (parent[x] != x) {
        parent[x] = parent[parent[x]];
        x = parent[x];
      }
      return x;
    }

    void union(int a, int b) {
      final ra = find(a);
      final rb = find(b);
      if (ra != rb) parent[rb] = ra;
    }

    String normKey(String s) =>
        s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\u4e00-\u9fff\u3040-\u30ff]+'), '');

    final seenTokenOwner = <String, int>{};
    for (var i = 0; i < roms.length; i++) {
      final rom = roms[i];
      final rawName = rom.name.trim();
      final baseName =
          (rawName.isEmpty || rom.missingFromFs || rawName == rom.fileName)
              ? GameItem.cleanDisplayName(
                  rawName.isNotEmpty ? rawName : rom.fileName)
              : rawName;
      baseNames[i] = baseName;
      if (rom.igdbId != null ||
          rom.ssId != null ||
          rom.mobyId != null ||
          rom.raId != null ||
          rom.siblings.isNotEmpty) {
        continue;
      }
      for (final candidate in [baseName, ...rom.alternativeNames]) {
        final k = normKey(candidate);
        if (k.length < 2) continue;
        final owner = seenTokenOwner[k];
        if (owner == null) {
          seenTokenOwner[k] = i;
        } else {
          union(owner, i);
        }
      }
    }

    for (var i = 0; i < roms.length; i++) {
      final rom = roms[i];
      final downloadUrl = _api.buildRomDownloadUrl(_baseUrl, rom);
      final coverUrl = _api.buildCoverUrl(_baseUrl, rom);

      final baseName = baseNames[i];
      final displayName = GameMetadata.resolvePreferredTitle(
        originalTitle: baseName,
        alternativeNames: rom.alternativeNames,
        priorityOrder: titleLangOrder,
      );

      final String groupKey;
      if (rom.igdbId != null) {
        groupKey = 'igdb:${rom.igdbId}';
      } else if (rom.ssId != null) {
        groupKey = 'ss:${rom.ssId}';
      } else if (rom.mobyId != null) {
        groupKey = 'moby:${rom.mobyId}';
      } else if (rom.raId != null) {
        groupKey = 'ra:${rom.raId}';
      } else if (rom.siblings.isNotEmpty) {
        var minId = rom.id;
        for (final s in rom.siblings) {
          if (s.id < minId) minId = s.id;
        }
        groupKey = 'sib:$minId';
      } else {
        final rootIdx = find(i);
        groupKey = 'alias:${normKey(baseNames[rootIdx])}';
      }

      games.add(GameItem(
        filename: rom.fileName,
        displayName: displayName,
        url: downloadUrl,
        cachedCoverUrl: coverUrl,
        providerConfig: config,
        groupKey: groupKey,
      ));

      int? releaseYear;
      String? releaseDate;
      if (rom.firstReleaseDate != null) {
        // RomM/IGDB gives Unix seconds, but guard against ms values
        final raw = rom.firstReleaseDate!;
        final ms = raw > 9999999999 ? raw : raw * 1000;
        final dt = DateTime.fromMillisecondsSinceEpoch(ms);
        releaseYear = dt.year;
        releaseDate = dt.toIso8601String().split('T').first;
      }

      // Build full screenshot URLs (resolve relative paths)
      String? screenshotsCsv;
      if (rom.mergedScreenshots.isNotEmpty) {
        final fullUrls = rom.mergedScreenshots.map((s) {
          if (s.toLowerCase().startsWith('http')) return _api.effectiveUrl(s);
          return _api.effectiveUrl('$_baseUrl$s');
        }).toList();
        screenshotsCsv = fullUrls.join(',');
      }

      // Serialize siblings to JSON
      String? siblingsJson;
      if (rom.siblings.isNotEmpty) {
        final siblingData = rom.siblings.map((s) => {
              'name': s.name,
              if (s.fsNameNoExt != null) 'filename': s.fsNameNoExt,
            }).toList();
        siblingsJson = jsonEncode(siblingData);
      }

      final info = GameMetadataInfo(
        filename: rom.fileName,
        systemSlug: system.id,
        summary: rom.summary,
        genres: rom.genres,
        developer: rom.developer,
        publisher: rom.publisher,
        releaseYear: releaseYear,
        releaseDate: releaseDate,
        gameModes: rom.gameModes,
        rating: rom.averageRating,
        franchises: rom.franchises,
        themes: rom.themes,
        playerPerspectives: rom.playerPerspectives,
        ageRating: rom.ageRatings,
        screenshots: screenshotsCsv,
        fileSizeBytes: rom.fileSizeBytes,
        siblings: siblingsJson,
        lastUpdated: now,
      );

      if (info.hasContent) {
        metadata.add(info);
      }
    }

    // Persist metadata as side effect (non-blocking)
    if (metadata.isNotEmpty) {
      DatabaseService().saveGameMetadata(system.id, metadata).catchError((e) {
        debugPrint('RommProvider: failed to save metadata: $e');
      });
    }

    return games;
  }

  @override
  Future<DownloadHandle> resolveDownload(GameItem game) async {
    final routes = config.fallbackUrls.isEmpty ? <String>[]
        : HttpEndpointRoutes(_baseUrl, config.fallbackUrls).urlsFor(game.url);
    return HttpDownloadHandle(
      url: routes.isEmpty ? game.url : routes.first,
      fallbackUrls: routes.skip(1).toList(),
      headers: _authHeaders.isNotEmpty ? _authHeaders : null,
    );
  }

  @override
  Future<SourceConnectionResult> testConnection() async {
    return _api.testConnection(_baseUrl, auth: _auth);
  }

  @override
  String get displayLabel {
    final name = config.platformName;
    if (name != null) return 'RomM: $name';
    return 'RomM: ${config.url}';
  }
}
