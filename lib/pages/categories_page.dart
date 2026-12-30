import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../l10n/l10n_text.dart';
import '../models/category.dart';
import '../state/habit_repository.dart';
/// P8 分类管理页：列表、新建、重命名、拖动排序、删除。
class CategoriesPage extends StatefulWidget {
  const CategoriesPage({super.key});

  @override
  State<CategoriesPage> createState() => _CategoriesPageState();
}

class _CategoriesPageState extends State<CategoriesPage> {
  @override
  Widget build(BuildContext context) {
    final repo = context.watch<HabitRepository>();
    final scheme = Theme.of(context).colorScheme;
    final categories = repo.activeCategories;

    return Scaffold(
      appBar: AppBar(title: const Text('习惯分类')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showCategoryDialog(context, repo),
        icon: const Icon(Icons.add),
        label: const Text('新建分类'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                '拖动右侧把手调整顺序；删除分类不会删除习惯，习惯会回到「未分类」。',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ),
          ),
          Expanded(
            child: categories.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Text(
                        '还没有分类。新建分类后，可以在今日页按分类筛选习惯。',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ),
                  )
                : ReorderableListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
                    buildDefaultDragHandles: false,
                    itemCount: categories.length,
                    onReorderItem: (oldIndex, newIndex) async {
                      final list = [...categories];
                      final moved = list.removeAt(oldIndex);
                      list.insert(newIndex, moved);
                      try {
                        await repo.reorderCategories(
                          list.map((c) => c.id).toList(),
                        );
                      } catch (_) {
                        if (context.mounted) {
                          setState(() {});
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('排序保存失败，请重试')),
                          );
                        }
                      }
                    },
                    itemBuilder: (context, index) {
                      final category = categories[index];
                      final count = repo.habitCountInCategory(category.id);
                      return Padding(
                        key: ValueKey(category.id),
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Material(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          clipBehavior: Clip.antiAlias,
                          child: ListTile(
                            leading: ReorderableDragStartListener(
                              index: index,
                              child: Icon(
                                Icons.drag_handle,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            title: Text(category.name),
                            subtitle: Text('$count 个习惯'),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: tr('编辑分类'),
                                  icon: const Icon(Icons.edit_outlined),
                                  onPressed: () => _showCategoryDialog(
                                    context,
                                    repo,
                                    category: category,
                                  ),
                                ),
                                IconButton(
                                  tooltip: tr('删除分类'),
                                  icon: Icon(
                                    Icons.delete_outline,
                                    color: scheme.error,
                                  ),
                                  onPressed: () => _confirmDelete(
                                    context,
                                    repo,
                                    category,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    HabitRepository repo,
    Category category,
  ) async {
    final count = repo.habitCountInCategory(category.id);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('删除分类「${category.name}」？'),
        content: Text('该分类下的 $count 个习惯将回到「未分类」，打卡记录不受影响。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(80, 40),
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await repo.deleteCategory(category.id);
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('删除失败，请重试')),
      );
    }
  }
}

Future<void> _showCategoryDialog(
  BuildContext context,
  HabitRepository repo, {
  Category? category,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _CategoryDialog(repo: repo, category: category),
  );
}

class _CategoryDialog extends StatefulWidget {
  const _CategoryDialog({required this.repo, this.category});

  final HabitRepository repo;
  final Category? category;

  @override
  State<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends State<_CategoryDialog> {
  late final TextEditingController _controller;
  String? _errorText;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.category?.name ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _errorText = null;
    });
    final name = _controller.text.trim();
    try {
      if (widget.category == null) {
        await widget.repo.addCategory(name);
      } else {
        await widget.repo.renameCategory(widget.category!.id, name);
      }
      if (mounted) Navigator.pop(context);
    } on FormatException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorText = tr(e.message);
        _saving = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorText = tr('保存失败，请重试');
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final category = widget.category;
    return AlertDialog(
      title: Text(category == null ? '新建分类' : '编辑分类'),
      content: SizedBox(
        width: double.maxFinite,
        child: TextField(
          controller: _controller,
          autofocus: true,
          maxLength: 20,
          decoration: InputDecoration(
            hintText: tr('分类名称'),
            errorText: _errorText,
          ),
          onSubmitted: (_) => _submit(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(80, 40)),
          onPressed: _saving ? null : _submit,
          child: const Text('保存'),
        ),
      ],
    );
  }
}
