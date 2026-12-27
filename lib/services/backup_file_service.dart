import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// 从文件读取到的备份内容。
class BackupFileData {
  const BackupFileData({required this.name, required this.text});

  final String name;
  final String text;
}

/// 备份文件读写：通过系统文件选择器让用户选择保存位置或备份文件。
class BackupFileService {
  const BackupFileService();

  /// 弹出系统保存对话框，把备份文本保存为 JSON 文件。
  ///
  /// 返回保存的文件名；用户取消时返回 null。
  Future<String?> saveBackupFile(String text, {required String fileName}) async {
    final uri = await FilePicker.saveFile(
      dialogTitle: '选择备份保存位置',
      fileName: fileName,
      bytes: Uint8List.fromList(utf8.encode(text)),
      mimeType: 'application/json',
    );
    return uri == null ? null : fileName;
  }

  /// 弹出系统文件选择器，读取用户选择的备份文件文本。
  ///
  /// 用户取消时返回 null。
  Future<BackupFileData?> pickBackupFile() async {
    final file = await FilePicker.pickFile();
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    return BackupFileData(
      name: file.name,
      text: utf8.decode(bytes),
    );
  }
}
