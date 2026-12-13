import 'package:flutter/material.dart';

String formatTitleLangOrder(List<String> order) {
  const labels = {'zh': '繁中', 'ja': '日文', 'en': '英文'};
  return order.map((c) => labels[c] ?? c.toUpperCase()).join(' > ');
}

String formatRegionOrder(List<String> order) {
  if (order.isEmpty) return '台 > 港 > 亞 > 日 > 美';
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

const titleLangLabels = <String, String>{
  'zh': '繁體中文',
  'ja': '日本語',
  'en': 'English',
};

const regionLabels = <String, String>{
  'TW': '台灣 (TW)',
  'HK': '香港 (HK)',
  'AS': '亞洲 (Asia)',
  'JP': '日本 (Japan)',
  'US': '美國 (USA)',
  'EU': '歐洲 (Europe)',
  'W': '世界版 (World)',
};

Future<void> showPriorityOrderDialog({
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
