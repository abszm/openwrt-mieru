# openwrt-mieru

OpenWrt / ImmortalWrt 一键安装 mieru 官方客户端，出 SOCKS5 代理，dae 可接管做全屋透明代理。

## 永远能用的命令

路由器 SSH 里粘贴这两行：

```sh
wget -O /tmp/install-mieru.sh https://raw.githubusercontent.com/abszm/openwrt-mieru/main/install-mieru.sh
sh /tmp/install-mieru.sh
```

## 流程

1. 自动认架构下 mieru v3.40.0（x86_64 用 amd64，R2S 用 arm64，armv7 用 armv7），校验 SHA256，装到 `/usr/bin/mieru`，装好官方 init.d。
2. 一次粘贴节点信息，不用逐项输入，粘完按一次空行回车结束。支持：
   - `mierus://用户名:密码@服务器?port=端口&protocol=TCP` 简明链接
   - mihomo YAML 那段（`type: mieru` / `server:` / `port:` / `username:` / `password:`）
   - mieru JSON 配置
   - 标准 `mieru://` 是 base64，脚本解析不了，请贴上面三种。
3. 写配置到 `/etc/mieru_client_config.json`，开机自启，启动服务。
4. 自动测试：取直连 IP，再走 `127.0.0.1:1080` 取代理 IP，两个不一样就是通过。

节点信息只写进本机配置，不上传到任何地方。

## 直接带节点跑

```sh
sh /tmp/install-mieru.sh 'mierus://user:pass@1.2.3.4?port=36185&protocol=TCP'
```

或用环境变量：

```sh
MIERU_NODE='mierus://...' sh /tmp/install-mieru.sh
```

## 卸载

路由器 SSH 里粘贴这两行：

```sh
wget -O /tmp/uninstall-mieru.sh https://raw.githubusercontent.com/abszm/openwrt-mieru/main/uninstall-mieru.sh
sh /tmp/uninstall-mieru.sh
```

删掉服务（停用 + 去开机自启）、`/usr/bin/mieru`、`/etc/init.d/mieru`、`/etc/mieru_client_config.json`（里面有节点密码）。顺带装的 curl 不删，dae 本身也不动。想留配置以后重装：`KEEP_CONFIG=1 sh /tmp/uninstall-mieru.sh`。卸完记得把 dae 里 `socks5://127.0.0.1:1080` 那个节点去掉，不然走它的流量会断。

## 走 dae 透明代理

dae 里加一个节点即可：

```dae
node {
  'socks5://127.0.0.1:1080'
}
```

国内直连、国外走这个节点。
