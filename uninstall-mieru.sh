#!/bin/sh
# mieru 官方客户端卸载 - OpenWrt / ImmortalWrt
# 删: 服务(停用+去自启)、/usr/bin/mieru、/etc/init.d/mieru、/etc/mieru_client_config.json(里面有节点密码)
# 不删: 安装脚本顺带装的 curl(别的工具也可能用)、dae 本身
# 用法(路由器 SSH 里, 先下载再跑):
#   wget -O /tmp/uninstall-mieru.sh https://raw.githubusercontent.com/abszm/openwrt-mieru/main/uninstall-mieru.sh
#   sh /tmp/uninstall-mieru.sh
# 想留着配置以后重装: KEEP_CONFIG=1 sh /tmp/uninstall-mieru.sh
set -u

echo "== 卸载 mieru =="

if [ -x /etc/init.d/mieru ]; then
  /etc/init.d/mieru stop || true
  /etc/init.d/mieru disable || true
  echo "已停服务、已去开机自启"
else
  echo "服务脚本不存在, 跳过停服务"
fi

if command -v pkill >/dev/null 2>&1; then pkill -x mieru 2>/dev/null || true; fi
sleep 1

rm -f /etc/init.d/mieru /usr/bin/mieru /tmp/mieru.tar.gz /tmp/mieru
if [ "${KEEP_CONFIG:-}" = "1" ]; then
  echo "已保留配置 /etc/mieru_client_config.json (KEEP_CONFIG=1)"
else
  rm -f /etc/mieru_client_config.json
fi

echo "== 核对 =="
LEFT=""
[ -e /usr/bin/mieru ] && LEFT="$LEFT /usr/bin/mieru"
[ -e /etc/init.d/mieru ] && LEFT="$LEFT /etc/init.d/mieru"
[ -e /etc/mieru_client_config.json ] && [ "${KEEP_CONFIG:-}" != "1" ] && LEFT="$LEFT /etc/mieru_client_config.json"
if command -v pgrep >/dev/null 2>&1 && pgrep -x mieru >/dev/null 2>&1; then LEFT="$LEFT (mieru 进程还在跑)"; fi
if [ -n "$LEFT" ]; then echo "还有残留:$LEFT, 请手动处理"; exit 1; fi
echo "卸载干净: 二进制、服务、配置都已删掉"
echo "注意: dae 里如果还挂着 'socks5://127.0.0.1:1080' 这个节点, 记得去掉或重载 dae, 不然走它的流量会断"
