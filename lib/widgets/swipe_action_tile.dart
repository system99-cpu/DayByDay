import 'package:flutter/material.dart' hide Text;

import '../l10n/l10n_text.dart';
class SwipeAction {
  const SwipeAction({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
}

/// 左滑操作行：操作面板固定在卡片右侧显露；卡片主体不滑出屏幕。
/// 一次只允许一行展开，由父组件通过 [expanded] 控制。
class SwipeActionTile extends StatefulWidget {
  const SwipeActionTile({
    super.key,
    required this.child,
    required this.actions,
    required this.expanded,
    required this.onExpandedChanged,
  });

  final Widget child;
  final List<SwipeAction> actions;
  final bool expanded;
  final ValueChanged<bool> onExpandedChanged;

  static const double actionWidth = 96;

  @override
  State<SwipeActionTile> createState() => _SwipeActionTileState();
}

class _SwipeActionTileState extends State<SwipeActionTile> {
  double _reveal = 0; // 0.._maxReveal
  bool _dragging = false;

  double get _maxReveal => widget.actions.length * SwipeActionTile.actionWidth;

  @override
  void initState() {
    super.initState();
    _reveal = widget.expanded ? _maxReveal : 0;
  }

  @override
  void didUpdateWidget(covariant SwipeActionTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dragging && oldWidget.expanded != widget.expanded) {
      _reveal = widget.expanded ? _maxReveal : 0;
    }
    if (oldWidget.actions.length != widget.actions.length) {
      _reveal = _reveal.clamp(0.0, _maxReveal);
    }
  }

  void _onDragUpdate(DragUpdateDetails details) {
    final delta = -(details.primaryDelta ?? 0); // left drag increases reveal
    setState(() {
      _dragging = true;
      _reveal = (_reveal + delta).clamp(0.0, _maxReveal);
    });
  }

  void _onDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final shouldOpen = velocity < -250 ||
        (velocity >= -250 && _reveal > _maxReveal * 0.35);
    setState(() {
      _dragging = false;
      _reveal = shouldOpen ? _maxReveal : 0;
    });
    widget.onExpandedChanged(shouldOpen);
  }

  void _onDragCancel() {
    setState(() {
      _dragging = false;
      _reveal = widget.expanded ? _maxReveal : 0;
    });
  }

  void _close() {
    setState(() {
      _dragging = false;
      _reveal = 0;
    });
    widget.onExpandedChanged(false);
  }

  @override
  Widget build(BuildContext context) {
    final showActions = _reveal > 0 || widget.expanded;
    return ClipRect(
      child: Stack(
        children: [
          // 卡片主体保持原位。
          widget.child,
          // 右侧固定操作面板。
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: _maxReveal,
            child: Transform.translate(
              offset: Offset(_maxReveal - _reveal, 0),
              child: Row(
                children: [
                  for (final action in widget.actions)
                    Expanded(
                      child: Material(
                        color: action.color,
                        borderRadius: BorderRadius.circular(14),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () {
                            _close();
                            action.onTap();
                          },
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(action.icon, color: Colors.white, size: 20),
                              const SizedBox(height: 4),
                              Text(
                                action.label,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          // 展开时：点击左半区收起。
          if (showActions)
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              right: _maxReveal,
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _close,
                onHorizontalDragUpdate: _onDragUpdate,
                onHorizontalDragEnd: _onDragEnd,
                onHorizontalDragCancel: _onDragCancel,
              ),
            ),
          // 关闭时：滑动触发层。
          if (!showActions)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onHorizontalDragUpdate: _onDragUpdate,
                onHorizontalDragEnd: _onDragEnd,
                onHorizontalDragCancel: _onDragCancel,
              ),
            ),
        ],
      ),
    );
  }
}
