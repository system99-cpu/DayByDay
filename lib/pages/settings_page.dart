import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../state/habit_repository.dart';

/// 设置页：备份导出/导入、已归档习惯管理、关于。
///
/// 骨架阶段的备份方式是“复制 JSON 文本 / 粘贴 JSON 文本”，
/// 不依赖任何服务器，正好对应“零运维个人使用”的定位；
/// 后续可在此基础上封装 WebDAV 上传或文件选择器。
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<HabitRepository>();
    final scheme = Theme.of(context).colorScheme;
    final archived = repo.archivedHabits;

    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (repo.legacyMigrationError != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.errorContainer,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.warning_amber_rounded,
                      color: scheme.onErrorContainer),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      repo.legacyMigrationError!,
                      style: TextStyle(color: scheme.onErrorContainer),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
          ],
          _groupTitle('数据备份', scheme),
          _card(
            children: [
              ListTile(
                leading: const Icon(Icons.upload_file_outlined),
                title: const Text('导出备份'),
                subtitle: const Text('复制全部数据的 JSON 文本'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _showExport(context, repo),
              ),
              const Divider(height: 1, indent: 56),
              ListTile(
                leading: const Icon(Icons.download_outlined),
                title: const Text('导入备份'),
                subtitle: const Text('粘贴 JSON 文本覆盖当前数据'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _showImport(context, repo),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _groupTitle('已归档习惯（${archived.length}）', scheme),
          _card(
            children: archived.isEmpty
                ? [
                    ListTile(
                      leading: Icon(Icons.inbox_outlined,
                          color: scheme.onSurfaceVariant),
                      title: Text(
                        '暂无归档习惯',
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ),
                  ]
                : [
                    for (final habit in archived)
                      ListTile(
                        leading: Icon(habit.icon, color: habit.color),
                        title: Text(habit.name),
                        trailing: TextButton(
                          onPressed: () => repo.archiveHabit(habit.id, archived: false),
                          child: const Text('恢复'),
                        ),
                      ),
                  ],
          ),
          const SizedBox(height: 20),
          _groupTitle('关于', scheme),
          _card(
            children: const [
              ListTile(
                leading: Icon(Icons.info_outline),
                title: Text('每日小习惯'),
                subtitle: Text('版本 1.0.0 · 本地存储 · 数据仅保存在本机'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _groupTitle(String text, ColorScheme scheme) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: scheme.onSurfaceVariant,
          ),
        ),
      );

  Widget _card({required List<Widget> children}) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: Column(children: children),
      );

  Future<void> _showExport(BuildContext context, HabitRepository repo) async {
    final data = await repo.exportBackup();
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('导出备份'),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('复制下面的文本保存好，在新设备“导入备份”即可恢复。'),
              const SizedBox(height: 12),
              Flexible(
                child: Container(
                  constraints: const BoxConstraints(maxHeight: 200),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F0F7),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      data,
                      style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('关闭'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(96, 40)),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: data));
              if (!context.mounted) return;
              Navigator.pop(dialogContext);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('已复制备份文本')),
              );
            },
            icon: const Icon(Icons.copy),
            label: const Text('复制'),
          ),
        ],
      ),
    );
  }

  Future<void> _showImport(BuildContext context, HabitRepository repo) async {
    final controller = TextEditingController();
    final shouldImport = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('导入备份'),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('粘贴之前导出的备份文本，导入后将覆盖当前全部数据。'),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                maxLines: 6,
                decoration: const InputDecoration(hintText: '{"version":1,"data":...}'),
                style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(80, 40)),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('导入'),
          ),
        ],
      ),
    );
    if (shouldImport != true) return;
    final text = controller.text.trim();
    if (text.isEmpty) return;
    try {
      // 预检与恢复使用同一输入变量，不二次读取、不改写。
      final preview = repo.previewBackup(text);
      if (preview.isEmpty) {
        if (!context.mounted) return;
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('确认清空数据？'),
            content: const Text('该备份不包含任何习惯或打卡记录，继续导入将清空当前全部数据。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('继续导入'),
              ),
            ],
          ),
        );
        if (confirmed != true) return;
      }
      await repo.restoreFromBackup(text, allowEmpty: preview.isEmpty);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('导入成功')),
      );
    } on FormatException {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('导入失败：备份文本格式不正确')),
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('导入失败：数据写入异常，原数据保持不变')),
      );
    }
  }
}
