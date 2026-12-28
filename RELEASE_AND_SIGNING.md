# 正式签名及发布规范（RELEASE_AND_SIGNING）

## 正式证书信息

- Keystore 文件名：`zhiqianli-release-key.jks`
- Alias：`zhiqianli`
- 证书 SHA-256 指纹：`0308dc936fbb86b513bc6ba7af0b255f2f8344f372233c33b50fe9d99cd4b183`
- 不得重新生成密钥。

## GitHub Secrets 变量名称

- `ANDROID_RELEASE_KEYSTORE_BASE64`
- `ANDROID_RELEASE_KEYSTORE_PASSWORD`
- `ANDROID_RELEASE_KEY_ALIAS`
- `ANDROID_RELEASE_KEY_PASSWORD`

## 正式构建安全要求

- Release 构建必须使用正式签名，禁止 Debug 签名。
- 缺少签名参数时构建中止。
- 密钥文件仅写入 CI 临时目录，构建后清理。
- 不上传密钥文件到 GitHub。

## APK 校验方法

- `apksigner verify --verbose --print-certs` 校验证书 SHA-256。
- 包名必须为 `com.funny.habit.daily_habit`。
- 版本必须与 `pubspec.yaml` 一致。
- 必须包含 `arm64-v8a` 原生库。

## 签名密钥丢失风险

- 密钥丢失将导致无法更新已安装应用（包名相同但签名不同无法覆盖安装）。
- 签名文件及加密备份必须离线保存，不得上传到 GitHub。

## 不得写入的内容

- Keystore 密码。
- 备份恢复口令。
- 私钥内容。
- Base64 编码的完整密钥。
- 任何 GitHub Secret 的实际值。