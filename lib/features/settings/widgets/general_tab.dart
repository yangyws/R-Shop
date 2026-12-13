import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/app_providers.dart';
import '../../onboarding/widgets/ra_onboarding_screen.dart';
import '../config_mode_screen.dart';
import '../models/settings_entry.dart';
import '../sources_screen.dart';
import 'settings_list_view.dart';

/// Native language names for supported locales (always displayed in their own language).
const _localeNames = <String, String>{
  'en': 'English',
  'de': 'Deutsch',
  'es': 'Espa\u00f1ol',
  'fr': 'Fran\u00e7ais',
  'pt': 'Portugu\u00eas',
  'ja': '\u65e5\u672c\u8a9e',
  'zh': '繁體中文',
};

String _formatTitleLangOrder(List<String> order) {
  const labels = {'zh': '繁中', 'ja': '日文', 'en': '英文'};
  return order.map((c) => labels[c] ?? c.toUpperCase()).join(' > ');
}

String _formatRegionOrder(List<String> order) {
  if (order.isEmpty) return '台/港/亞 > 日 > 美 > 歐';
  const labels = {
    'TW': '台',
    'HK': '港',
    'AS': '亞',
    'JP': '日',
    'US': '美',
    'EU': '歐',
    'W': '世界',
  };
  return order.take(5).map((c) => labels[c] ?? c).join(' > ');
}

const _titleLangLabels = <String, String>{
  'zh': '繁體中文',
  'ja': '日本語',
  'en': 'English',
};

const _regionLabels = <String, String>{
  'TW': '台灣 (TW)',
  'HK': '香港 (HK)',
  'AS': '亞洲 (Asia)',
  'JP': '日本 (Japan)',
  'US': '美國 (USA)',
  'EU': '歐洲 (Europe)',
  'W': '世界版 (World)',
};

Future<void> _showPriorityOrderDialog({
  required BuildContext context,
  required String title,
  required IconData icon,
  required List<String> initialOrder,
  required Map<String, String> labels,
  required VoidCallback onTick,
  required Future<void> Function(List<String>) onSave,
}) async {
  final items = List<String>.from(initialOrder);
  await showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.72),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => Dialog(
        backgroundColor: const Color(0xFF141414),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.14)),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: Colors.redAccent.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(icon, color: Colors.redAccent, size: 18),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '拖曳左側把手或點 ▲▼ 調整順位',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.55),
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: (items.length * 52.0).clamp(156.0, 364.0),
                  child: ReorderableListView.builder(
                    buildDefaultDragHandles: false,
                    proxyDecorator: (child, index, animation) => Material(
                      color: Colors.transparent,
                      elevation: 6,
                      child: child,
                    ),
                    itemCount: items.length,
                    onReorder: (oldIndex, newIndex) {
                      onTick();
                      setState(() {
                        if (newIndex > oldIndex) newIndex -= 1;
                        final moved = items.removeAt(oldIndex);
                        items.insert(newIndex, moved);
                      });
                    },
                    itemBuilder: (context, index) {
                      final code = items[index];
                      return Container(
                        key: ValueKey(code),
                        margin: const EdgeInsets.only(bottom: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1D1D1D),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: index == 0
                                ? Colors.redAccent.withValues(alpha: 0.55)
                                : Colors.white.withValues(alpha: 0.08),
                          ),
                        ),
                        child: Row(
                          children: [
                            ReorderableDragStartListener(
                              index: index,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 12),
                                child: Icon(
                                  Icons.drag_indicator,
                                  color: Colors.white.withValues(alpha: 0.45),
                                  size: 18,
                                ),
                              ),
                            ),
                            Container(
                              width: 22,
                              height: 22,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: index == 0
                                    ? Colors.redAccent
                                    : Colors.white.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '${index + 1}',
                                style: TextStyle(
                                  color: index == 0
                                      ? Colors.white
                                      : Colors.white70,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                labels[code] ?? code,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.keyboard_arrow_up, size: 20),
                              color: index > 0
                                  ? Colors.white70
                                  : Colors.white.withValues(alpha: 0.18),
                              onPressed: index > 0
                                  ? () {
                                      onTick();
                                      setState(() {
                                        final m = items.removeAt(index);
                                        items.insert(index - 1, m);
                                      });
                                    }
                                  : null,
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.keyboard_arrow_down, size: 20),
                              color: index < items.length - 1
                                  ? Colors.white70
                                  : Colors.white.withValues(alpha: 0.18),
                              onPressed: index < items.length - 1
                                  ? () {
                                      onTick();
                                      setState(() {
                                        final m = items.removeAt(index);
                                        items.insert(index + 1, m);
                                      });
                                    }
                                  : null,
                            ),
                            const SizedBox(width: 4),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () {
                        onTick();
                        Navigator.of(ctx).pop();
                      },
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white70,
                      ),
                      child: const Text('取消'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () async {
                        onTick();
                        await onSave(items);
                        if (ctx.mounted) Navigator.of(ctx).pop();
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.redAccent,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text('套用'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class SettingsGeneralTab extends ConsumerWidget {
  final FocusNode firstFocusNode;

  const SettingsGeneralTab({super.key, required this.firstFocusNode});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = L.of(context);
    final isHomeGrid = ref.watch(homeLayoutProvider);
    final hideEmpty = ref.watch(hideEmptyConsolesProvider);
    final layout = ref.watch(controllerLayoutProvider);
    final localeOverride = ref.watch(localeProvider);
    final titleLangOrder = ref.watch(titleLanguagePriorityProvider);
    final regionOrder = ref.watch(regionPriorityProvider);
    final localeName = localeOverride == null
        ? l.settings_languageSystem
        : _localeNames[localeOverride.languageCode] ?? localeOverride.languageCode;
    final localeShort = localeOverride == null
        ? 'AUTO'
        : localeOverride.languageCode.toUpperCase();

    return SettingsListView(
      firstFocusNode: firstFocusNode,
      sections: [
        SettingsSection(l.settings_sectionLibrary, [
          SettingsEntry.nav(
            icon: Icons.cloud_outlined,
            title: l.settings_mySources,
            subtitle: l.settings_mySourcesSubtitle,
            onSelect: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const SourcesScreen())),
          ),
          SettingsEntry.nav(
            icon: Icons.tune,
            title: l.settings_consoleSettings,
            subtitle: l.settings_consoleSettingsSubtitle,
            onSelect: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const ConfigModeScreen())),
          ),
          SettingsEntry.nav(
            icon: Icons.emoji_events_outlined,
            title: l.settings_retroAchievements,
            subtitle: l.settings_retroAchievementsSubtitle,
            onSelect: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) =>
                        const RaOnboardingScreen(popOnSuccess: false))),
          ),
        ]),
        SettingsSection(l.settings_sectionDisplay, [
          SettingsEntry.toggle(
            title: l.settings_homeLayout,
            subtitle: isHomeGrid ? l.settings_homeLayoutGrid : l.settings_homeLayoutCarousel,
            value: isHomeGrid,
            onChanged: () {
              ref.read(feedbackServiceProvider).tick();
              ref.read(homeLayoutProvider.notifier).toggle();
            },
          ),
          SettingsEntry.toggle(
            title: l.settings_hideEmptyConsoles,
            subtitle: l.settings_hideEmptyConsolesSubtitle,
            value: hideEmpty,
            onChanged: () {
              ref.read(hideEmptyConsolesProvider.notifier).toggle();
              ref.read(feedbackServiceProvider).tick();
            },
          ),
          SettingsEntry.cycle(
            title: l.settings_controllerButtons,
            subtitle: switch (layout) {
              ControllerLayout.nintendo => l.settings_controllerNintendo,
              ControllerLayout.xbox => 'Xbox (A/B & X/Y swapped)',
              ControllerLayout.playstation =>
                'PlayStation (\u2715 \u25CB \u25A1 \u25B3)',
            },
            displayValue: switch (layout) {
              ControllerLayout.nintendo => l.settings_controllerNin,
              ControllerLayout.xbox => l.settings_controllerXbox,
              ControllerLayout.playstation => l.settings_controllerPs,
            },
            onCycle: () {
              ref.read(feedbackServiceProvider).tick();
              ref.read(controllerLayoutProvider.notifier).cycle();
            },
          ),
          SettingsEntry.cycle(
            title: l.settings_language,
            subtitle: localeName,
            displayValue: localeShort,
            onCycle: () {
              ref.read(feedbackServiceProvider).tick();
              ref.read(localeProvider.notifier).cycle(L.supportedLocales);
            },
          ),
          SettingsEntry.nav(
            icon: Icons.translate_outlined,
            title: '遊戲名稱語言優先順序',
            subtitle: _formatTitleLangOrder(titleLangOrder),
            onSelect: () {
              final feedback = ref.read(feedbackServiceProvider);
              feedback.tick();
              _showPriorityOrderDialog(
                context: context,
                title: '遊戲名稱語言優先順序',
                icon: Icons.translate_outlined,
                initialOrder: titleLangOrder,
                labels: _titleLangLabels,
                onTick: feedback.tick,
                onSave: (order) =>
                    ref.read(titleLanguagePriorityProvider.notifier).setOrder(order),
              );
            },
          ),
          SettingsEntry.nav(
            icon: Icons.public_outlined,
            title: '遊戲地區優先順序',
            subtitle: _formatRegionOrder(regionOrder),
            onSelect: () {
              final feedback = ref.read(feedbackServiceProvider);
              feedback.tick();
              _showPriorityOrderDialog(
                context: context,
                title: '遊戲地區優先順序',
                icon: Icons.public_outlined,
                initialOrder: regionOrder,
                labels: _regionLabels,
                onTick: feedback.tick,
                onSave: (order) =>
                    ref.read(regionPriorityProvider.notifier).setOrder(order),
              );
            },
          ),
        ]),
      ],
    );
  }
}
