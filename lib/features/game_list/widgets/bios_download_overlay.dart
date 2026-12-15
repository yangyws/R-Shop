import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/input/overlay_scope.dart';
import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/config/provider_config.dart';
import '../../../providers/app_providers.dart';
import '../../../services/romm_api_service.dart';

/// Controller-friendly modal for listing and downloading RomM BIOS/firmware
/// files into `<targetFolder>/bios/`.
class BiosDownloadOverlay extends ConsumerStatefulWidget {
  const BiosDownloadOverlay({
    super.key,
    required this.systemName,
    required this.targetFolder,
    required this.rommProviders,
    required this.accentColor,
    required this.onClose,
  });

  final String systemName;
  final String targetFolder;
  final List<ProviderConfig> rommProviders;
  final Color accentColor;
  final VoidCallback onClose;

  @override
  ConsumerState<BiosDownloadOverlay> createState() =>
      _BiosDownloadOverlayState();
}

class _BiosDownloadOverlayState extends ConsumerState<BiosDownloadOverlay> {
  final FocusNode _focusNode = FocusNode(debugLabel: 'BiosDownloadOverlay');
  final ScrollController _scrollController = ScrollController();

  bool _loading = true;
  String? _error;
  List<({RommFirmware fw, ProviderConfig provider, String baseUrl})> _items =
      const [];
  final Set<String> _installedNames = {};
  final Map<int, double> _progress = {};
  final Set<int> _cloudQueued = {};
  bool _downloadingAll = false;
  int _selectedIndex = 0;

  String get _biosDirPath => '${widget.targetFolder}/bios';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final biosDir = Directory(_biosDirPath);
      if (await biosDir.exists()) {
        await for (final entity in biosDir.list()) {
          if (entity is File) {
            final name = entity.uri.pathSegments.lastWhere(
              (s) => s.isNotEmpty,
              orElse: () => '',
            );
            if (name.isNotEmpty) _installedNames.add(name);
          }
        }
      }

      final api = RommApiService();
      final loaded =
          <({RommFirmware fw, ProviderConfig provider, String baseUrl})>[];
      String? lastErr;

      for (final provider in widget.rommProviders) {
        final pid = provider.platformId;
        if (pid == null) continue;
        final urls = [
          if (provider.url != null && provider.url!.isNotEmpty) provider.url!,
          ...provider.fallbackUrls,
        ];
        for (final baseUrl in urls) {
          try {
            final list = await api.fetchFirmware(
              baseUrl,
              pid,
              auth: provider.auth,
            );
            for (final fw in list) {
              loaded.add((fw: fw, provider: provider, baseUrl: baseUrl));
            }
            lastErr = null;
            break;
          } catch (e) {
            lastErr = e.toString();
          }
        }
      }

      if (!mounted) return;
      setState(() {
        _items = loaded;
        _loading = false;
        if (loaded.isEmpty && lastErr != null) {
          _error = lastErr;
        }
        if (_selectedIndex >= _items.length) {
          _selectedIndex = _items.isEmpty ? 0 : _items.length - 1;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _activateItem(int index) async {
    if (index < 0 || index >= _items.length) return;
    final entry = _items[index];
    final fw = entry.fw;
    if (_progress.containsKey(fw.id)) return;

    final api = RommApiService();
    if (fw.missingFromFs) {
      setState(() => _progress[fw.id] = 0.0);
      try {
        await api.requestCloudFirmwareDownload(
          entry.baseUrl,
          fw.id,
          auth: entry.provider.auth,
        );
        if (!mounted) return;
        setState(() {
          _progress.remove(fw.id);
          _cloudQueued.add(fw.id);
        });
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _progress.remove(fw.id);
          _error = '雲端下載啟動失敗：$e';
        });
      }
      return;
    }

    setState(() => _progress[fw.id] = 0.0);
    try {
      final biosDir = Directory(_biosDirPath);
      if (!await biosDir.exists()) {
        await biosDir.create(recursive: true);
      }
      final destPath = '$_biosDirPath/${fw.fileName}';
      final tmpPath = '$destPath.part';
      await api.downloadFirmware(
        entry.baseUrl,
        fw,
        tmpPath,
        auth: entry.provider.auth,
        onProgress: (received, total) {
          if (!mounted) return;
          final ratio = total > 0 ? (received / total).clamp(0.0, 1.0) : 0.0;
          setState(() => _progress[fw.id] = ratio);
        },
      );
      await File(tmpPath).rename(destPath);
      if (!mounted) return;
      setState(() {
        _progress.remove(fw.id);
        _installedNames.add(fw.fileName);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _progress.remove(fw.id);
        _error = '下載 ${fw.fileName} 失敗：$e';
      });
    }
  }

  Future<void> _downloadAllReady() async {
    if (_downloadingAll) return;
    setState(() => _downloadingAll = true);
    try {
      for (var i = 0; i < _items.length; i++) {
        if (!mounted) break;
        final fw = _items[i].fw;
        if (!fw.missingFromFs && !_installedNames.contains(fw.fileName)) {
          await _activateItem(i);
        }
      }
    } finally {
      if (mounted) setState(() => _downloadingAll = false);
    }
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowUp && _items.isNotEmpty) {
      setState(() =>
          _selectedIndex = (_selectedIndex - 1 + _items.length) % _items.length);
      ref.read(feedbackServiceProvider).tick();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown && _items.isNotEmpty) {
      setState(() => _selectedIndex = (_selectedIndex + 1) % _items.length);
      ref.read(feedbackServiceProvider).tick();
      return KeyEventResult.handled;
    }
    if ((key == LogicalKeyboardKey.gameButtonA ||
            key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.select) &&
        _items.isNotEmpty) {
      ref.read(feedbackServiceProvider).confirm();
      _activateItem(_selectedIndex);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.gameButtonX) {
      ref.read(feedbackServiceProvider).confirm();
      _downloadAllReady();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.gameButtonB ||
        key == LogicalKeyboardKey.escape ||
        key == LogicalKeyboardKey.goBack) {
      ref.read(feedbackServiceProvider).cancel();
      widget.onClose();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  static String _formatSize(int bytes) {
    if (bytes <= 0) return '—';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final rs = context.rs;
    final hasReadyToDownload = _items.any(
      (e) => !e.fw.missingFromFs && !_installedNames.contains(e.fw.fileName),
    );

    return OverlayFocusScope(
      priority: OverlayPriority.dialog,
      isVisible: true,
      onClose: widget.onClose,
      child: Focus(
        focusNode: _focusNode,
        autofocus: true,
        onKeyEvent: _onKeyEvent,
        child: Container(
          color: Colors.black.withValues(alpha: 0.78),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 560,
                maxHeight: rs.screenHeight * 0.82,
              ),
              child: Container(
                margin: const EdgeInsets.all(20),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceColor,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: widget.accentColor.withValues(alpha: 0.4),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.memory_rounded,
                          color: widget.accentColor,
                          size: 22,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '${widget.systemName} · BIOS / 韌體',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (hasReadyToDownload)
                          TextButton.icon(
                            onPressed: _downloadingAll ? null : _downloadAllReady,
                            icon: const Icon(Icons.download_for_offline, size: 16),
                            label: Text(_downloadingAll ? '下載中...' : '[X] 全部下載'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '儲存路徑：$_biosDirPath',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.grey.shade500,
                        fontSize: 11,
                        fontFamily: 'monospace',
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _error!,
                        style: const TextStyle(
                          color: Colors.redAccent,
                          fontSize: 12,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    if (_loading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 32),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (_items.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        child: Center(
                          child: Text(
                            '此平台在 RomM 上目前沒有可下載的 BIOS / 韌體檔案',
                            style: TextStyle(
                              color: Colors.grey.shade400,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      )
                    else
                      Flexible(
                        child: ListView.separated(
                          controller: _scrollController,
                          shrinkWrap: true,
                          itemCount: _items.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 6),
                          itemBuilder: (context, index) {
                            final entry = _items[index];
                            final fw = entry.fw;
                            final isSelected = index == _selectedIndex;
                            final isInstalled = _installedNames.contains(fw.fileName);
                            final prog = _progress[fw.id];
                            final isQueued = _cloudQueued.contains(fw.id);

                            final Color statusColor;
                            final String statusText;
                            if (prog != null) {
                              statusColor = widget.accentColor;
                              statusText = fw.missingFromFs
                                  ? '排程中...'
                                  : '${(prog * 100).round()}%';
                            } else if (isInstalled) {
                              statusColor = Colors.greenAccent;
                              statusText = '已下載';
                            } else if (isQueued) {
                              statusColor = Colors.lightBlueAccent;
                              statusText = 'NAS 下載中';
                            } else if (fw.missingFromFs) {
                              statusColor = Colors.lightBlueAccent;
                              statusText = '雲端 (Cloud)';
                            } else {
                              statusColor = widget.accentColor;
                              statusText = '可下載';
                            }

                            return InkWell(
                              onTap: () {
                                setState(() => _selectedIndex = index);
                                _activateItem(index);
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? widget.accentColor.withValues(alpha: 0.16)
                                      : AppTheme.cardColor,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: isSelected
                                        ? widget.accentColor
                                        : Colors.white12,
                                    width: isSelected ? 1.5 : 1,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            fw.fileName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            _formatSize(fw.fileSizeBytes),
                                            style: TextStyle(
                                              color: Colors.grey.shade500,
                                              fontSize: 11,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: statusColor.withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(
                                          color: statusColor.withValues(alpha: 0.45),
                                        ),
                                      ),
                                      child: Text(
                                        statusText,
                                        style: TextStyle(
                                          color: statusColor,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    const SizedBox(height: 12),
                    const Center(
                      child: Text(
                        '↑↓ 選擇 · [A] 下載 / 觸發雲端 · [X] 全部下載 · [B] 返回',
                        style: TextStyle(
                          color: Colors.white38,
                          fontSize: 10,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
