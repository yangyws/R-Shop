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
  required List<String> initialOrder,
  required Map<String, String> labels,
  required Future<void> Function(List<String>) onSave,
}) async {
  final items = List<String>.from(initialOrder);
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E1E),
        title: Text(title, style: const TextStyle(color: Colors.white, fontSize: 16)),
        content: SizedBox(
          width: 340,
          height: (items.length * 52.0).clamp(156.0, 360.0),
          child: ReorderableListView.builder(
            buildDefaultDragHandles: false,
            itemCount: items.length,
            onReorder: (oldIndex, newIndex) {
              setState(() {
                if (newIndex > oldIndex) newIndex -= 1;
                final moved = items.removeAt(oldIndex);
                items.insert(newIndex, moved);
              });
            },
            itemBuilder: (context, index) {
              final code = items[index];
              return ListTile(
                key: ValueKey(code),
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                leading: ReorderableDragStartListener(
                  index: index,
                  child: const Padding(
                    padding: EdgeInsets.all(6),
                    child: Icon(Icons.drag_handle, color: Colors.white54, size: 20),
                  ),
                ),
                title: Text(
                  '${index + 1}. ${labels[code] ?? code}',
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_upward, size: 18),
                      color: index > 0 ? Colors.white70 : Colors.white24,
                      onPressed: index > 0
                          ? () => setState(() {
                                final m = items.removeAt(index);
                                items.insert(index - 1, m);
                              })
                          : null,
                    ),
                    IconButton(
                      icon: const Icon(Icons.arrow_downward, size: 18),
                      color: index < items.length - 1 ? Colors.white70 : Colors.white24,
                      onPressed: index < items.length - 1
                          ? () => setState(() {
                                final m = items.removeAt(index);
                                items.insert(index + 1, m);
                              })
                          : null,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () async {
              await onSave(items);
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('套用'),
          ),
        ],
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
              ref.read(feedbackServiceProvider).tick();
              _showPriorityOrderDialog(
                context: context,
                title: '拖曳排序：遊戲名稱語言',
                initialOrder: titleLangOrder,
                labels: _titleLangLabels,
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
              ref.read(feedbackServiceProvider).tick();
              _showPriorityOrderDialog(
                context: context,
                title: '拖曳排序：遊戲地區版本',
                initialOrder: regionOrder,
                labels: _regionLabels,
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
