import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/screen_layout.dart';
import '../../../l10n/app_localizations.dart';
import '../../../widgets/console_hud.dart';

String formatTitleLangOrder(L l, List<String> order) {
  final labels = {
    'zh': l.settings_langZhShort,
    'ja': l.settings_langJaShort,
    'en': l.settings_langEnShort,
  };
  return order.map((c) => labels[c] ?? c.toUpperCase()).join(' > ');
}

String formatRegionOrder(L l, List<String> order) {
  final labels = {
    'TW': l.settings_regionTwShort,
    'HK': l.settings_regionHkShort,
    'AS': l.settings_regionAsShort,
    'JP': l.settings_regionJpShort,
    'US': l.settings_regionUsShort,
    'EU': l.settings_regionEuShort,
    'W': l.settings_regionWShort,
  };
  final target = order.isEmpty ? ['TW', 'HK', 'AS', 'JP', 'US'] : order.take(5);
  return target.map((c) => labels[c] ?? c).join(' > ');
}

Map<String, String> buildTitleLangLabels(L l) => {
      'zh': l.settings_langZh,
      'ja': l.settings_langJa,
      'en': l.settings_langEn,
    };

Map<String, String> buildRegionLabels(L l) => {
      'TW': l.settings_regionTw,
      'HK': l.settings_regionHk,
      'AS': l.settings_regionAs,
      'JP': l.settings_regionJp,
      'US': l.settings_regionUs,
      'EU': l.settings_regionEu,
      'W': l.settings_regionW,
    };

Future<void> showPriorityOrderDialog({
  required BuildContext context,
  required String title,
  IconData? icon,
  required List<String> initialOrder,
  required Map<String, String> labels,
  required VoidCallback onTick,
  required Future<void> Function(List<String>) onSave,
}) async {
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => _PriorityOrderScreen(
        title: title,
        initialOrder: initialOrder,
        labels: labels,
        onTick: onTick,
        onSave: onSave,
      ),
    ),
  );
}

class _PriorityOrderScreen extends StatefulWidget {
  final String title;
  final List<String> initialOrder;
  final Map<String, String> labels;
  final VoidCallback onTick;
  final Future<void> Function(List<String>) onSave;

  const _PriorityOrderScreen({
    required this.title,
    required this.initialOrder,
    required this.labels,
    required this.onTick,
    required this.onSave,
  });

  @override
  State<_PriorityOrderScreen> createState() => _PriorityOrderScreenState();
}

class _PriorityOrderScreenState extends State<_PriorityOrderScreen> {
  late final List<String> _items = List<String>.from(widget.initialOrder);
  final FocusNode _focusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();
  final Map<String, GlobalKey> _itemKeys = {};

  int _focusedIndex = 0;
  bool _grabbed = false;
  bool _saving = false;

  @override
  void dispose() {
    _focusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _ensureItemVisible(int index) {
    if (index < 0 || index >= _items.length || !_scrollController.hasClients) {
      return;
    }
    final ctx = _itemKeys[_items[index]]?.currentContext;
    final ro = ctx?.findRenderObject();
    if (ro == null) return;
    final viewport = RenderAbstractViewport.of(ro);
    final topOffset = viewport.getOffsetToReveal(ro, 0.0).offset;
    final bottomOffset = viewport.getOffsetToReveal(ro, 1.0).offset;
    final current = _scrollController.offset;
    final maxExtent = _scrollController.position.maxScrollExtent;
    if (current > topOffset) {
      _scrollController.jumpTo(topOffset.clamp(0.0, maxExtent));
    } else if (current < bottomOffset) {
      _scrollController.jumpTo(bottomOffset.clamp(0.0, maxExtent));
    }
  }

  void _moveItem(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= _items.length) return;
    widget.onTick();
    setState(() {
      final moved = _items.removeAt(index);
      _items.insert(target, moved);
      _focusedIndex = target;
    });
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _ensureItemVisible(target));
  }

  Future<void> _applyAndClose() async {
    if (_saving) return;
    setState(() => _saving = true);
    widget.onTick();
    await widget.onSave(_items);
    if (mounted) Navigator.of(context).pop();
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || _saving) return KeyEventResult.ignored;
    final key = event.logicalKey;

    if (key == LogicalKeyboardKey.gameButtonB ||
        key == LogicalKeyboardKey.escape ||
        key == LogicalKeyboardKey.goBack ||
        key == LogicalKeyboardKey.backspace) {
      widget.onTick();
      if (_grabbed) {
        setState(() => _grabbed = false);
      } else {
        Navigator.of(context).pop();
      }
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.gameButtonStart ||
        key == LogicalKeyboardKey.gameButtonY) {
      _applyAndClose();
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.arrowUp) {
      if (_grabbed) {
        _moveItem(_focusedIndex, -1);
      } else if (_focusedIndex > 0) {
        widget.onTick();
        setState(() => _focusedIndex--);
        WidgetsBinding.instance
            .addPostFrameCallback((_) => _ensureItemVisible(_focusedIndex));
      }
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.arrowDown) {
      if (_grabbed) {
        _moveItem(_focusedIndex, 1);
      } else if (_focusedIndex < _items.length - 1) {
        widget.onTick();
        setState(() => _focusedIndex++);
        WidgetsBinding.instance
            .addPostFrameCallback((_) => _ensureItemVisible(_focusedIndex));
      }
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.arrowLeft) {
      _moveItem(_focusedIndex, -1);
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.arrowRight) {
      _moveItem(_focusedIndex, 1);
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.gameButtonA ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.space) {
      widget.onTick();
      setState(() => _grabbed = !_grabbed);
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final rs = context.rs;
    final topPadding = rs.safeAreaTop + (rs.isSmall ? 56 : 72);

    return ScreenLayout(
      backgroundColor: Colors.black,
      accentColor: AppTheme.primaryColor,
      body: Focus(
        focusNode: _focusNode,
        autofocus: true,
        onKeyEvent: _handleKeyEvent,
        child: Stack(
          children: [
            Positioned.fill(
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF1A1A1A), Colors.black],
                  ),
                ),
              ),
            ),
            Column(
              children: [
                SizedBox(height: topPadding),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 800),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: rs.spacing.lg,
                              vertical: rs.spacing.xs,
                            ),
                            child: Text(
                              l.settings_priorityReorderHint,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.5),
                                fontSize: rs.isSmall ? 12 : 13,
                              ),
                            ),
                          ),
                          Expanded(
                            child: ReorderableListView.builder(
                              scrollController: _scrollController,
                              padding: EdgeInsets.fromLTRB(
                                rs.spacing.lg,
                                rs.spacing.sm,
                                rs.spacing.lg,
                                rs.spacing.md,
                              ),
                              buildDefaultDragHandles: false,
                              proxyDecorator: (child, index, animation) =>
                                  Material(
                                color: Colors.transparent,
                                elevation: 6,
                                child: child,
                              ),
                              itemCount: _items.length,
                              onReorder: (oldIndex, newIndex) {
                                widget.onTick();
                                setState(() {
                                  if (newIndex > oldIndex) newIndex -= 1;
                                  final moved = _items.removeAt(oldIndex);
                                  _items.insert(newIndex, moved);
                                  _focusedIndex = newIndex;
                                });
                              },
                              itemBuilder: (context, index) {
                                final code = _items[index];
                                final itemKey = _itemKeys.putIfAbsent(
                                    code, GlobalKey.new);
                                final isFocused = _focusedIndex == index;
                                final isGrabbed = isFocused && _grabbed;
                                return GestureDetector(
                                  key: itemKey,
                                  onTap: () {
                                    widget.onTick();
                                    setState(() {
                                      if (_focusedIndex == index) {
                                        _grabbed = !_grabbed;
                                      } else {
                                        _focusedIndex = index;
                                        _grabbed = true;
                                      }
                                    });
                                  },
                                  child: Container(
                                    margin: const EdgeInsets.only(bottom: 10),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 14,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isGrabbed
                                          ? AppTheme.primaryColor
                                              .withValues(alpha: 0.28)
                                          : isFocused
                                              ? AppTheme.primaryColor
                                                  .withValues(alpha: 0.12)
                                              : Colors.white
                                                  .withValues(alpha: 0.04),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        width: isGrabbed
                                            ? 2.5
                                            : (isFocused ? 2.0 : 1.0),
                                        color: isFocused
                                            ? AppTheme.primaryColor
                                            : Colors.white
                                                .withValues(alpha: 0.08),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        ReorderableDragStartListener(
                                          index: index,
                                          child: Padding(
                                            padding: const EdgeInsets.only(
                                                right: 12),
                                            child: Icon(
                                              Icons.drag_indicator,
                                              color: isGrabbed
                                                  ? Colors.white
                                                  : Colors.white
                                                      .withValues(alpha: 0.45),
                                              size: 20,
                                            ),
                                          ),
                                        ),
                                        Container(
                                          width: 24,
                                          height: 24,
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                            color: isGrabbed || isFocused
                                                ? AppTheme.primaryColor
                                                : Colors.white
                                                    .withValues(alpha: 0.12),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            '${index + 1}',
                                            style: TextStyle(
                                              color: isGrabbed || isFocused
                                                  ? Colors.white
                                                  : Colors.white70,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Text(
                                            widget.labels[code] ?? code,
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 15,
                                              fontWeight: isFocused
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                        if (isGrabbed)
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.swap_vert_rounded,
                                                color: Colors.white
                                                    .withValues(alpha: 0.9),
                                                size: 18,
                                              ),
                                              const SizedBox(width: 4),
                                              const Text(
                                                '移動中',
                                                style: TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ],
                                          ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                SizedBox(height: rs.isSmall ? 64 : 76),
              ],
            ),
            _buildHeader(rs),
            ConsoleHud(
              dpad: (
                label: '↕',
                action: _grabbed ? '調整順序' : '選擇',
              ),
              a: HudAction(
                _grabbed ? '放下' : '抓取',
                onTap: () {
                  widget.onTick();
                  setState(() => _grabbed = !_grabbed);
                },
              ),
              b: HudAction(
                _grabbed ? '取消抓取' : l.common_back,
                onTap: () {
                  widget.onTick();
                  if (_grabbed) {
                    setState(() => _grabbed = false);
                  } else {
                    Navigator.of(context).pop();
                  }
                },
              ),
              y: HudAction(
                l.settings_priorityApply,
                onTap: _applyAndClose,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(Responsive rs) {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.black,
              Color.fromRGBO(0, 0, 0, 0.9),
              Color.fromRGBO(0, 0, 0, 0.6),
              Colors.transparent,
            ],
            stops: [0.0, 0.5, 0.8, 1.0],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: rs.isSmall ? 16.0 : 24.0,
              vertical: rs.isSmall ? 8.0 : 12.0,
            ),
            child: Text(
              widget.title.toUpperCase(),
              style: TextStyle(
                fontSize: rs.isSmall ? 18 : 22,
                fontWeight: FontWeight.w900,
                color: Colors.white,
                letterSpacing: 4,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
