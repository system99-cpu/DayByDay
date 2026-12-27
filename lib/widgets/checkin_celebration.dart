import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
/// 打卡成功后弹出小红花：第 N 次打卡显示 N 朵。
/// 达到当日目标时追加祝贺文案；有鼓励语时显示在花朵下方。
void showCheckinCelebration(
  BuildContext context, {
  required int count,
  required int target,
  String? encouragement,
}) {
  final overlay = Overlay.maybeOf(context);
  // ignore: avoid_print
  print('CELEBRATION overlay=${overlay != null} count=$count');
  if (overlay == null) return;
  _CheckinCelebrationHost.show(
    overlay,
    count: count,
    target: target,
    encouragement: encouragement,
  );
}

class _CheckinCelebrationHost {
  static OverlayEntry? _entry;

  static void show(
    OverlayState overlay, {
    required int count,
    required int target,
    String? encouragement,
  }) {
    _entry?.remove();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _CheckinCelebration(
        count: count,
        target: target,
        encouragement: encouragement,
        onDone: () {
          if (identical(_entry, entry)) {
            _entry = null;
          }
          entry.remove();
        },
      ),
    );
    _entry = entry;
    overlay.insert(entry);
  }
}

class _CheckinCelebration extends StatefulWidget {
  const _CheckinCelebration({
    required this.count,
    required this.target,
    required this.encouragement,
    required this.onDone,
  });

  final int count;
  final int target;
  final String? encouragement;
  final VoidCallback onDone;

  @override
  State<_CheckinCelebration> createState() => _CheckinCelebrationState();
}

class _CheckinCelebrationState extends State<_CheckinCelebration> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 2800), widget.onDone);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // ignore: avoid_print
    print('CELEBRATION_BUILD count=${widget.count}');
    final count = widget.count < 1 ? 1 : widget.count;
    final allCompleted = widget.count >= widget.target;
    final flowerSize = count > 12 ? 20.0 : 28.0;
    final encouragement = widget.encouragement?.trim() ?? '';
    return IgnorePointer(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.8, end: 1),
            duration: const Duration(milliseconds: 220),
            builder: (_, value, child) =>
                Transform.scale(scale: value, child: child),
            child: Material(
              color: Colors.transparent,
              child: Container(
                key: const ValueKey('checkin-celebration'),
                constraints: const BoxConstraints(maxWidth: 320),
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.black26,
                      blurRadius: 18,
                      offset: Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Wrap(
                      key: const ValueKey('checkin-flowers'),
                      alignment: WrapAlignment.center,
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        for (var i = 0; i < count; i++)
                          Icon(
                            Icons.local_florist,
                            key: ValueKey('checkin-flower-${i + 1}'),
                            color: Colors.red,
                            size: flowerSize,
                          ),
                      ],
                    ),
                    if (encouragement.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        encouragement,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    if (allCompleted) ...[
                      const SizedBox(height: 10),
                      Text(
                        tr('太棒了！今日目标全部完成！'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.red.shade700,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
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
