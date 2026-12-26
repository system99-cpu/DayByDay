/// 分类模型（FEATURE-001 schema v2）。
///
/// 软删除时间 `deletedAtMs` 非空表示 tombstone；名称唯一只作用于有效分类。
class Category {
  final String id;
  final String name;
  final int sortOrder;
  final int createdAtMs;
  final int updatedAtMs;
  final int rev;
  final bool dirty;

  /// 软删除时间；null 表示有效。
  final int? deletedAtMs;

  const Category({
    required this.id,
    required this.name,
    required this.sortOrder,
    required this.createdAtMs,
    required this.updatedAtMs,
    this.rev = 1,
    this.dirty = true,
    this.deletedAtMs,
  });

  bool get deleted => deletedAtMs != null;

  Category copyWith({
    String? name,
    int? sortOrder,
    int? createdAtMs,
    int? updatedAtMs,
    int? rev,
    bool? dirty,
    int? deletedAtMs,
    bool clearDeletedAt = false,
  }) {
    return Category(
      id: id,
      name: name ?? this.name,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAtMs: createdAtMs ?? this.createdAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      rev: rev ?? this.rev,
      dirty: dirty ?? this.dirty,
      deletedAtMs: clearDeletedAt ? null : (deletedAtMs ?? this.deletedAtMs),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'sortOrder': sortOrder,
        'createdAtMs': createdAtMs,
        'updatedAtMs': updatedAtMs,
        'rev': rev,
        'dirty': dirty,
        'deletedAt': deletedAtMs,
      };

  factory Category.fromJson(Map<String, dynamic> json) {
    return Category(
      id: json['id'] as String,
      name: json['name'] as String,
      sortOrder: json['sortOrder'] as int,
      createdAtMs: json['createdAtMs'] as int,
      updatedAtMs: json['updatedAtMs'] as int,
      rev: json['rev'] as int,
      dirty: json['dirty'] as bool,
      deletedAtMs: json['deletedAt'] as int?,
    );
  }
}
