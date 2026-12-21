# 项目命名与目录管理规范

适用于 `~/Developer` 下的所有项目（含 DayByDay、FundamentalAudit 及今后新建项目）。

## 1. 目录结构

```text
Developer/
├── Projects/          # 每个项目一个独立目录，各自拥有独立 Git 仓库
│   ├── DayByDay/
│   └── FundamentalAudit/
├── Tools/             # 开发工具、脚本，不放入项目目录
└── Archives/          # 已归档项目（保留完整历史，不再开发）
```

- 项目目录位于 `Developer/Projects/<ProjectName>`，使用 PascalCase，例如 `DayByDay`、`FundamentalAudit`。
- 项目代码与开发工具分离，工具不放进项目目录。
- 每个项目是独立 Git 仓库，不共享父级仓库。
- 归档项目移动到 `Developer/Archives/<ProjectName>_Archive_<YYYYMMDD>`，保留原始文件与提交历史。
- 不在项目根目录下混放临时文件；IDE 临时文件、构建缓存由 `.gitignore` 排除。

## 2. 命名规则

| 对象 | 规范 | 示例 |
|---|---|---|
| 项目目录 / Git 仓库 | PascalCase | `DayByDay` |
| 中文产品名 | 单独管理，与英文名分开 | 至千里 |
| 英文产品名 | PascalCase | DayByDay |
| Dart 文件 | snake_case | `habit_repository.dart` |
| Dart 类 / 枚举 | PascalCase | `HabitRepository` |
| Dart 变量 / 方法 | lowerCamelCase | `toggleCheckIn` |
| Dart 常量 | lowerCamelCase 或 `k` 前缀 | `kHabitIcons` |
| 数据库表 / 字段 | snake_case | `check_ins`、`created_at` |
| 文档文件 | 英文大写或英文大写加编号；架构文档可用小写 | `README.md`、`PROJECT_CONVENTIONS.md`、`db-schema.md` |
| 归档目录 | `<ProjectName>_Archive_<YYYYMMDD>` | `MonkeyCode_Archive_20261221` |

说明：

- 不再使用工具名（如 MonkeyCode）作为产品名或项目名。
- 文档标题用中文，文件名保持清晰的英文，避免空格与中文文件名。
- Android 桌面显示名可使用中文产品名；`applicationId`、Dart 包名等标识变更须先评估影响并确认。

## 3. Git 规范

- 每个项目独立仓库，默认主分支 `main`。
- 不重写已发布历史，不使用 `push --force` 覆盖共享历史。
- 提交信息采用前缀 + 简短中文/英文描述：

| 前缀 | 用途 |
|---|---|
| `feat:` | 新功能 |
| `fix:` | 缺陷修复 |
| `docs:` | 文档 |
| `refactor:` | 重构（不改行为） |
| `test:` | 测试 |
| `chore:` | 构建、依赖、工程配置 |
| `ops:` | 目录、迁移、环境等工程管理操作 |

- 一次提交聚焦一个主题；提交前运行 `flutter analyze` 与相关测试。
- 迁移、归档等不可逆操作前先建立基线快照，并在文档中记录基线与新路径。

## 4. 新项目初始化清单

1. 在 `Developer/Projects/<ProjectName>` 创建项目。
2. `git init -b main`，配置 `.gitignore`。
3. 建立 `README.md`、`CHANGELOG.md`、`PROJECT_STATUS.md`、`docs/`。
4. 在 `docs/` 中记录数据 schema、架构与迁移设计。
5. 首个提交为可构建、可测试的基线。

## 5. 常用命令

```bash
cd ~/Developer/Projects/DayByDay
flutter analyze
flutter test
git status
git log --oneline
```
