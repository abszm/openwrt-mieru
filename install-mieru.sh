#!/bin/sh
# mieru 官方客户端全自动安装 - OpenWrt / ImmortalWrt
# v3.40.0, 流程: 装二进制 -> 一次粘贴节点 -> 写配置 -> 启用并启动 -> 自动测试
# 用法(路由器 SSH 里, 先下载再跑, 不要用管道):
#   wget -O /tmp/install-mieru.sh <链接>
#   sh /tmp/install-mieru.sh
# 也可以直接带节点跑, 不用交互:
#   sh /tmp/install-mieru.sh 'mierus://user:pass@1.2.3.4?port=36185&protocol=TCP'
#   MIERU_NODE='mierus://...' sh /tmp/install-mieru.sh
# 节点信息只写进本机 /etc/mieru_client_config.json, 不上传到任何地方
set -eu
VER="3.40.0"

json_escape() { printf "%s" "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'; }
yaml_field() { printf "%s" "$PASTE" | grep -i "^[[:space:]-]*$1:" | head -1 | sed -e 's/^[^:]*:[[:space:]]*//' -e "s/^['\"]//" -e "s/['\"].*$//" -e 's/[[:space:]]*$//'; }
json_field() { printf "%s" "$PASTE" | grep -o "\"$1\"[[:space:]]*:[[:space:]]*\"[^\"]*\"" | head -1 | sed -e "s/\"$1\"[[:space:]]*:[[:space:]]*\"//" -e 's/"$//'; }
query_param() { printf "%s" "$QUERY" | tr '&' '\n' | grep "^$1=" | head -1 | cut -d= -f2-; }

# --- 1. 按架构装二进制 ---
case "$(uname -m)" in
  x86_64) ARCH="amd64"; SHA="f08a4fd67eaa2819a30dda62ad6c2955dfd898563da133040f800b9ad3e2401f" ;;
  aarch64) ARCH="arm64"; SHA="64e18982ad5a4bace2b055acea7269d900ba8259377630051aca9066046b879c" ;;
  armv7l|armv7*) ARCH="armv7"; SHA="2b124c7cf56b99af6033b76e38df9e2389eb3ee6d1e06d3042e56e189c7ec978" ;;
  *) echo "不支持的架构: $(uname -m)"; exit 1 ;;
esac
echo "== 1/4 安装: 架构 $(uname -m) -> ${ARCH}, mieru v${VER} =="
URL="https://github.com/enfein/mieru/releases/download/v${VER}/mieru_${VER}_linux_${ARCH}.tar.gz"
cd /tmp; rm -f mieru.tar.gz
wget -O mieru.tar.gz "$URL" || wget -O mieru.tar.gz "https://ghfast.top/${URL}" || curl -L -o mieru.tar.gz "$URL"
if command -v sha256sum >/dev/null 2>&1; then
  echo "${SHA}  mieru.tar.gz" | sha256sum -c - || { echo "SHA256 校验失败, 停止"; exit 1; }
fi
tar -xzf mieru.tar.gz; cp -f mieru /usr/bin/mieru; chmod +x /usr/bin/mieru
wget -O /etc/init.d/mieru "https://raw.githubusercontent.com/enfein/mieru/main/configs/examples/etc_initd_mieru" \
  || wget -O /etc/init.d/mieru "https://cdn.jsdelivr.net/gh/enfein/mieru@main/configs/examples/etc_initd_mieru"
chmod +x /etc/init.d/mieru
echo "安装完成: /usr/bin/mieru"

# --- 2. 一次粘贴节点 ---
echo "== 2/4 节点信息: 一次粘贴, 不用逐项输入 =="
echo "支持: mierus:// 链接, 或 mihomo YAML 那段, 或 mieru JSON"
echo "粘完按一次空行回车结束. 只取第一个节点."
if [ -n "${1:-}" ]; then PASTE="$1";
elif [ -n "${MIERU_NODE:-}" ]; then PASTE="$MIERU_NODE";
elif [ -n "${MIERU_SERVER:-}" ]; then
  SERVER="$MIERU_SERVER"; PORT="${MIERU_PORT:-36185}"; PROTO="${MIERU_PROTO:-TCP}"; USER="${MIERU_USER:-}"; PASS="${MIERU_PASS:-}"; MUX="MULTIPLEXING_LOW"; HANDSHAKE="HANDSHAKE_STANDARD"; MTU="1400"; PASTE="__env__"
else
  PASTE=""
  if [ -c /dev/tty ]; then exec 3</dev/tty; else exec 3<&0; fi
  while IFS= read -r _line <&3; do
    _line=$(printf "%s" "$_line" | tr -d '\r')
    if [ -z "$_line" ] && [ -n "$PASTE" ]; then break; fi
    if [ -n "$PASTE" ]; then PASTE="$PASTE
$_line"; else PASTE="$_line"; fi
  done
  exec 3<&-
fi

if [ "$PASTE" = "__env__" ]; then
  if [ -z "${USER:-}" ] || [ -z "${PASS:-}" ]; then echo "环境变量缺了用户名或密码: 只给了 MIERU_SERVER, 还要再给 MIERU_USER 和 MIERU_PASS, 补上再跑一次"; exit 1; fi
fi

if [ "$PASTE" != "__env__" ]; then
  # 去掉首尾空白和换行, 只留第一条 mierus 链接(如果贴了多条)
  PASTE=$(printf "%s" "$PASTE" | tr -d '\r')
  case "$PASTE" in
    *mieru://*)
      if printf "%s" "$PASTE" | grep -q "mierus://"; then PASTE=$(printf "%s" "$PASTE" | grep -o "mierus://[^[:space:]\"']*" | head -1); fi
      ;;
  esac
  case "$PASTE" in
    mieru://*)
      echo "这是标准 mieru:// 链接, 是 base64, 脚本解析不了."
      echo "请贴 mierus:// 简明链接, 或 mihomo YAML 那段. 在有 mieru 的电脑上跑 mieru export config simple 就能拿到 mierus://"
      exit 1;;
    mierus://*)
      _rest=${PASTE#mierus://}
      _up=${_rest%%@*}; USER=${_up%%:*}; PASS=${_up#*:}
      _after=${_rest#*@}; SERVER=${_after%%\?*}; SERVER=${SERVER%%/*}; SERVER=${SERVER%%:*}
      case "$_after" in *\?*) QUERY=${_after#*\?};; *) QUERY="";; esac
      PORT=$(query_param port | cut -d- -f1); PROTO=$(query_param protocol); MUX=$(query_param multiplexing); HANDSHAKE=$(query_param handshake-mode); MTU=$(query_param mtu)
      ;;
    *server:*|*type:*mieru*)
      SERVER=$(yaml_field server); PORT=$(yaml_field port); PROTO=$(yaml_field transport); [ -z "$PROTO" ] && PROTO=$(yaml_field protocol)
      USER=$(yaml_field username); PASS=$(yaml_field password); MUX=$(yaml_field multiplexing); HANDSHAKE=$(yaml_field handshake-mode); [ -z "$HANDSHAKE" ] && HANDSHAKE=$(yaml_field handshakeMode)
      ;;
    *ipAddress*|*profiles*)
      SERVER=$(json_field ipAddress); PORT=$(printf "%s" "$PASTE" | grep -o '"port"[[:space:]]*:[[:space:]]*[0-9]*' | head -1 | grep -o '[0-9]*$')
      USER=$(json_field name); PASS=$(json_field password); PROTO="TCP"; MUX="MULTIPLEXING_LOW"; HANDSHAKE="HANDSHAKE_STANDARD"
      ;;
    *)
      echo "没认出你贴的格式. 请贴 mierus:// 链接, 或 mihomo YAML 那段, 或 mieru JSON."
      exit 1;;
  esac
  [ -z "${PORT:-}" ] && PORT="36185"
  [ -z "${PROTO:-}" ] && PROTO="TCP"
  PROTO=$(printf "%s" "$PROTO" | tr 'a-z' 'A-Z')
  [ -z "${MUX:-}" ] && MUX="MULTIPLEXING_LOW"
  [ -z "${HANDSHAKE:-}" ] && HANDSHAKE="HANDSHAKE_STANDARD"
  [ -z "${MTU:-}" ] && MTU="1400"
  case "$PORT" in ''|*[!0-9]*) echo "端口解析失败: $PORT"; exit 1;; esac
  if [ -z "${SERVER:-}" ] || [ -z "${USER:-}" ] || [ -z "${PASS:-}" ]; then echo "解析失败: 服务器/用户名/密码缺了一项, 请检查粘贴内容"; exit 1; fi
fi
echo "解析到: ${SERVER}:${PORT}/${PROTO}, 用户: ${USER}, 密码长度: ${#PASS} 位"

# --- 3. 写配置并启用 ---
echo "== 3/4 启用 =="
cat > /etc/mieru_client_config.json <<EOF
{
  "profiles": [
    {
      "profileName": "default",
      "user": { "name": "$(json_escape "$USER")", "password": "$(json_escape "$PASS")" },
      "servers": [
        { "ipAddress": "$(json_escape "$SERVER")", "portBindings": [{ "port": ${PORT}, "protocol": "${PROTO}" }] }
      ],
      "mtu": ${MTU},
      "multiplexing": { "level": "${MUX}" },
      "handshakeMode": "${HANDSHAKE}"
    }
  ],
  "activeProfile": "default",
  "rpcPort": 8964,
  "socks5Port": 1080,
  "socks5ListenLAN": true,
  "httpProxyPort": 8080,
  "httpProxyListenLAN": true,
  "loggingLevel": "ERROR"
}
EOF
/etc/init.d/mieru enable || true
/etc/init.d/mieru restart || /etc/init.d/mieru start
sleep 3

# --- 4. 自动测试 ---
echo "== 4/4 自动测试 =="
if ! command -v curl >/dev/null 2>&1; then
  echo "没装 curl, 正在安装 curl 再测..."
  if command -v apk >/dev/null 2>&1; then apk add curl >/dev/null 2>&1 || true
  elif command -v opkg >/dev/null 2>&1; then opkg update >/dev/null 2>&1; opkg install curl >/dev/null 2>&1 || true
  fi
fi
if command -v curl >/dev/null 2>&1; then
  DIRECT_IP="$(curl -s -m 10 https://ifconfig.me || echo "直连失败")"
  PROXY_IP="$(curl -s -m 15 -x socks5h://127.0.0.1:1080 https://ifconfig.me || echo "")"
  echo "直连 IP: ${DIRECT_IP}"
  if [ -n "$PROXY_IP" ]; then
    echo "代理 IP: ${PROXY_IP}"
    if [ "$PROXY_IP" != "$DIRECT_IP" ]; then echo "通过: SOCKS5 1080 已通, 出口已换成代理 IP"; else echo "注意: 代理通了, 但出口 IP 和直连一样, 请核对节点"; fi
  else
    echo "失败: SOCKS5 1080 没通. 查: /etc/init.d/mieru status; logread -e mieru; 再核对节点信息"
    exit 1
  fi
else
  echo "没装 curl, 跳过联网测试. 手动测: curl -x socks5h://127.0.0.1:1080 https://ifconfig.me"
fi
echo "完成. 要走 dae 透明代理, dae 里加节点 'socks5://127.0.0.1:1080' 即可"
