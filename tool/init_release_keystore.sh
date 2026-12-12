#!/usr/bin/env bash
# 生成 release keystore 与 android/key.properties。
# 只在本机跑一次；产物都在仓库外（.secrets/）或被 gitignore，不进版本库。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SECRETS="${PAPER_SECRETS_DIR:-$ROOT/../.secrets/paper_space}"
KS="$SECRETS/paper-space-release.jks"
PROPS="$ROOT/android/key.properties"
ALIAS="paper-space"

mkdir -p "$SECRETS"
if [ -f "$KS" ]; then
  echo "keystore 已存在，未覆盖：$KS"
  exit 0
fi

PW="$(python -c "import secrets,string;print(''.join(secrets.choice(string.ascii_letters+string.digits) for _ in range(24)))")"

keytool -genkeypair -v \
  -keystore "$KS" -alias "$ALIAS" -keyalg RSA -keysize 2048 -validity 9125 \
  -storepass "$PW" -keypass "$PW" \
  -dname "CN=Paper Space, OU=Personal, O=Paper Space, L=Unknown, ST=Unknown, C=CN" >/dev/null

cat > "$SECRETS/README.txt" <<EOF
纸间 release 签名材料（勿提交、勿上传）

keystore: $KS
alias:    $ALIAS
storePassword / keyPassword: $PW
算法/长度: RSA 2048
有效期:    9125 天（约 25 年）
生成时间:  $(date -Iseconds)
EOF

# Gradle 的 file() 按 Windows 路径解析；bash 里是 /e/... 形式，这里转一下。
if command -v cygpath >/dev/null 2>&1; then
  WIN_KS="$(cygpath -m "$KS")"
else
  WIN_KS="$KS"
fi

cat > "$PROPS" <<EOF
storeFile=$WIN_KS
storePassword=$PW
keyAlias=$ALIAS
keyPassword=$PW
EOF

echo "keystore: $KS"
echo "key.properties: $PROPS"
echo "密码写在 $SECRETS/README.txt（不回显）"
