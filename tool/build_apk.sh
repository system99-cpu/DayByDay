#!/usr/bin/env bash
# 统一发布脚本：版本号只来自 pubspec.yaml 的 version: <版本名>+<构建号>。
# 用法：
#   tool/build_apk.sh                              只构建并校验，产物在 build/dist/
#   tool/build_apk.sh --upload                     构建后上传 GitHub prerelease
#   tool/build_apk.sh --upload --notes "更新说明"   构建后上传，并带更新说明
# 生成规则：
#   文件名 zhiqianli-<版本名>-build<构建号>.apk
#   标签   v<版本名>-build<构建号>
# 同一标签已存在于 GitHub 时拒绝上传，必须先增加 pubspec.yaml 的构建号。
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT="$(pwd)"

UPLOAD=0
NOTES=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --upload) UPLOAD=1; shift ;;
    --notes) NOTES="${2:-}"; shift 2 ;;
    *) echo "未知参数: $1" >&2; exit 2 ;;
  esac
done

# 1. 读取并校验版本号
VERSION="$(sed -n 's/^version:[[:space:]]*//p' pubspec.yaml | awk 'NR==1' | tr -d '\r' | tr -d '[:space:]')"
if [[ ! "$VERSION" =~ ^([0-9]+\.[0-9]+\.[0-9]+)\+([0-9]+)$ ]]; then
  echo "错误：pubspec.yaml 的 version 必须是 <版本名>+<构建号>，当前为: ${VERSION:-空}" >&2
  exit 1
fi
VERSION_NAME="${BASH_REMATCH[1]}"
BUILD_NUMBER="${BASH_REMATCH[2]}"
TAG="v${VERSION_NAME}-build${BUILD_NUMBER}"
APK_NAME="zhiqianli-${VERSION_NAME}-build${BUILD_NUMBER}.apk"
echo "== 版本: ${VERSION_NAME}+${BUILD_NUMBER}  标签: ${TAG}  文件名: ${APK_NAME} =="

# 2. 上传前先检查标签是否已存在
TOKEN=""
REPO=""
if [[ "$UPLOAD" == "1" ]]; then
  TOKEN="$(printf "protocol=https\nhost=github.com\n\n" | git credential fill 2>/dev/null | sed -n 's/^password=//p')"
  if [[ -z "$TOKEN" ]]; then
    echo "错误：拿不到 GitHub 凭据（git credential fill）" >&2
    exit 1
  fi
  ORIGIN="$(git remote get-url origin)"
  REPO="$(printf '%s' "$ORIGIN" | sed -E 's#^https://github.com/##; s#^git@github.com:##; s#\.git$##')"
  if [[ -z "$REPO" || "$REPO" != */* ]]; then
    echo "错误：无法从 origin 解析 GitHub 仓库: ${ORIGIN}" >&2
    exit 1
  fi
  CODE="$(curl -s -o /dev/null -w '%{http_code}' \
    -H "Authorization: Bearer $TOKEN" -H "Accept: application/vnd.github+json" \
    "https://api.github.com/repos/${REPO}/releases/tags/${TAG}")"
  if [[ "$CODE" == "200" ]]; then
    echo "错误：GitHub 已存在标签 ${TAG}。请先在 pubspec.yaml 增加构建号（+$((BUILD_NUMBER + 1))）再发布。" >&2
    exit 1
  fi
  echo "== 标签 ${TAG} 未被占用，允许上传 =="
fi

# 3. 构建工具环境
if [[ -z "${JAVA_HOME:-}" && -d "/Applications/Android Studio.app/Contents/jbr/Contents/Home" ]]; then
  export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
fi
ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
BUILD_TOOLS="$(ls "$ANDROID_HOME/build-tools" | sort -t. -k1,1n -k2,2n -k3,3n | tail -1)"
APKSIGNER="$ANDROID_HOME/build-tools/$BUILD_TOOLS/apksigner"
AAPT2="$ANDROID_HOME/build-tools/$BUILD_TOOLS/aapt2"
if [[ ! -x "$APKSIGNER" || ! -x "$AAPT2" ]]; then
  echo "错误：找不到 apksigner / aapt2（ANDROID_HOME=${ANDROID_HOME}）" >&2
  exit 1
fi

# 4. 构建 release 包
flutter build apk --release --no-tree-shake-icons
SOURCE_APK="build/app/outputs/flutter-apk/app-release.apk"
[[ -f "$SOURCE_APK" ]] || { echo "错误：构建产物不存在: $SOURCE_APK" >&2; exit 1; }

# 5. 校验签名和包内版本号
SIGN_OUT="$("$APKSIGNER" verify --verbose "$SOURCE_APK" 2>/dev/null || true)"
printf '%s\n' "$SIGN_OUT" | grep "^Verifies" >/dev/null \
  || { echo "错误：APK 签名校验失败" >&2; exit 1; }
BADGING="$("$AAPT2" dump badging "$SOURCE_APK" 2>/dev/null | awk 'NR==1')"
ACTUAL_NAME="$(printf '%s' "$BADGING" | sed -n "s/.*versionName='\([^']*\)'.*/\1/p")"
ACTUAL_CODE="$(printf '%s' "$BADGING" | sed -n "s/.*versionCode='\([^']*\)'.*/\1/p")"
if [[ "$ACTUAL_NAME" != "$VERSION_NAME" || "$ACTUAL_CODE" != "$BUILD_NUMBER" ]]; then
  echo "错误：APK 版本与 pubspec.yaml 不一致（包内 ${ACTUAL_NAME}+${ACTUAL_CODE}，期望 ${VERSION}）" >&2
  exit 1
fi
echo "== 校验通过：签名有效，包内版本 ${ACTUAL_NAME}+${ACTUAL_CODE} =="

# 6. 产物命名
OUT_DIR="build/dist"
mkdir -p "$OUT_DIR"
OUT_APK="$OUT_DIR/$APK_NAME"
cp "$SOURCE_APK" "$OUT_APK"
SHA256="$(shasum -a 256 "$OUT_APK" | awk '{print $1}')"
SIZE="$(stat -f%z "$OUT_APK")"
echo "== 产物: ${ROOT}/${OUT_APK} (${SIZE} 字节) sha256=${SHA256} =="

if [[ "$UPLOAD" != "1" ]]; then
  exit 0
fi

# 7. 创建 prerelease 并上传
TITLE="至千里 ${VERSION_NAME}+${BUILD_NUMBER}"
BODY="${NOTES:-版本 ${VERSION_NAME}+${BUILD_NUMBER} 测试包。}"
JSON_FILE="$(mktemp)"
python3 - "$JSON_FILE" "$TAG" "$TITLE" "$BODY" <<'PY'
import json, sys
path, tag, title, body = sys.argv[1:5]
with open(path, 'w', encoding='utf-8') as f:
    json.dump({"tag_name": tag, "name": title, "body": body,
               "prerelease": True, "target_commitish": "main"}, f, ensure_ascii=False)
PY
RESP_FILE="$(mktemp)"
curl -s -X POST "https://api.github.com/repos/${REPO}/releases" \
  -H "Authorization: Bearer $TOKEN" -H "Accept: application/vnd.github+json" \
  --data-binary @"$JSON_FILE" > "$RESP_FILE"
RID="$(python3 -c "import json,sys;print(json.load(open(sys.argv[1])).get('id',''))" "$RESP_FILE")"
rm -f "$JSON_FILE" "$RESP_FILE"
if [[ -z "$RID" ]]; then
  echo "错误：创建 GitHub release 失败" >&2
  exit 1
fi
curl -s -X POST "https://uploads.github.com/repos/${REPO}/releases/${RID}/assets?name=${APK_NAME}" \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/vnd.android.package-archive" \
  --data-binary @"$OUT_APK" > "$RESP_FILE"
python3 - "$RESP_FILE" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
print(f"== 已上传: {d.get('name')} {d.get('size')} 字节 {d.get('state')}")
print(d.get('browser_download_url'))
if d.get('state') != 'uploaded':
    sys.exit(1)
PY
rm -f "$RESP_FILE"
