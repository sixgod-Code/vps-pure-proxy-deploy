# vps-pure-proxy-deploy — 纯净 VPS 直连多协议部署方案（基础底座版 · 零垃圾公共优选）

> **核心理念：云端 VPS 只产纯净直连协议，绝不夹带未实测的垃圾公共优选；真正的 Cloudflare 边缘优选交给家里路由器本地实测。**  
> 本项目是 **「云+端黄金两件套」的第 1 环（基础底座）**，第 2 环（路由端自动优选增强插件）请配合 👉 **[`luci-app-cfedge`](https://github.com/sixgod-Code/luci-app-cfedge)** 使用。

---

## 为什么必须做“纯净直连底座”，并把“优选”剥离出去？

很多 VPS 一键脚本（如 `byJoey/dun` 等）默认会往你的订阅里塞进 **20~35 个公共“优选-*”节点**（来自第三方 `wetest` 或公开榜单），实战中存在 **3 大硬伤**：

1. **物理定律决定 VPS 测不准优选**：海外 VPS 机房（例如美国俄勒冈）测出来最快的 Cloudflare 节点一定是美国机房（`LAX`/`SEA`），它**根本不知道**从你家宽带（如北京联通/电信/移动）连哪个 CF IP 落香港 `HKG` 最快；
2. **订阅被大量垃圾节点污染**：实测某云主机默认订阅吐出 36 个节点，其中 33 个是未实测公共优选（连标榜“联通优选”的 5 个全都是绕洛杉矶 `LAX`、`0.01 Mbps` 的慢速 IP），既拖慢客户端测速又容易切到死节点；
3. **浪费小鸡资源**：后台每 3 小时定时抓外部榜单毫无意义。

### 最优解：云 + 端彻底职责分离

```text
┌──────────────────────────────────────────────────────────┐
│  第 1 环（本项目）：云端 VPS 纯净底座                      │
│  • 只输出 3~4 条纯净协议：Reality / AnyTLS / Hy2 / CF-WS  │
│  • 一键关闭内置公共优选垃圾源（但保留 CF-WS 服务端回源！）  │
│  • 附带 SSH 纯公钥防爆破加固 + GCP 195 GiB 流量熔断守护   │
└───────────────────────────┬──────────────────────────────┘
                            │ (可选增强：当直连丢包或被墙时)
                            ▼
┌──────────────────────────────────────────────────────────┐
│  第 2 环（增强插件）：路由器端 luci-app-cfedge             │
│  • 在家里 OpenWrt/ImmortalWrt 上走真实宽带直连测速        │
│  • 筛出对你家宽带真正最快的香港 HKG Top 3 优选 IP         │
│  • 自动套到本项目留好的 CF-WS 回源前面，出口仍是纯净 VPS  │
└──────────────────────────────────────────────────────────┘
```

---

## 四大核心协议怎么选？（小白一眼看懂）

| 协议 | 清晰推荐命名示例 | 传输方式 | 一句话定位 |
| :--- | :--- | :---: | :--- |
| **VLESS + Reality** | `🇺🇸 节点-Reality(原生抗封)` | TCP + TLS 1.3 | 🏆 **抗封锁最稳**，免证书、特征极像访问真实网站 |
| **AnyTLS** | `🇺🇸 节点-AnyTLS(原生低延迟)` | TCP + TLS | 🏆 **AI 交互/网页首包最快**，新一代防探测填充协议 |
| **Hysteria2 (Hy2)** | `🇺🇸 节点-Hy2(弱网抗丢包)` | UDP (QUIC) | 晚高峰高丢包线路暴力提速（GCP 免费机可不开） |
| **VLESS + CF-WS** | `🇺🇸 节点-CF-WS(默认回源)` | TCP + WS (CF) | **关键保留后端**，供本地路由器插件 [`luci-app-cfedge`](https://github.com/sixgod-Code/luci-app-cfedge) 套香港优选 IP 救命用 |

---

## 小白 4 步落地部署指南

### 第 1 步：新购 VPS 纯公钥 SSH 防爆破加固（防每日上万次爆破）

先确保本机公钥已写入目标 VPS 的 `~/.ssh/authorized_keys` 并测试免密登录后，执行（本脚本采用 `01-ssh-hardening.conf` 稳压云镜像自带的 `50-cloud-init.conf`，并自动验证公钥防锁死）：

```bash
# 先预演确认无误
curl -fsSL https://raw.githubusercontent.com/sixgod-Code/vps-pure-proxy-deploy/main/scripts/ssh-pubkey-hardening.sh | sudo DRY_RUN=1 bash

# 正式生效（零断线）
curl -fsSL https://raw.githubusercontent.com/sixgod-Code/vps-pure-proxy-deploy/main/scripts/ssh-pubkey-hardening.sh | sudo bash
```

### 第 2 步：部署 `sing-box` 多协议核心（以轻量无面板 `dun` 为例）

按需安装直连核心协议 + 1 条 `CF-WS` 回源后端（推荐 1C1G 低内存小鸡使用轻量 `sing-box` + `dun`，0 Web 面板常驻开销）：

```bash
# 安装基础协议（Reality + AnyTLS + CF-WS；若需弱网 UDP 再加 hy2）
sudo dun install all
```

### 第 3 步：一键关闭未实测公共优选垃圾源（核心瘦身步骤！）

部署完成后，立刻运行本仓库提供的一键清理脚本：自动备份 `/etc/dun/state.json` 为 `.bak`，关闭 `wetest` 与内置优选域名（**严格保留原订阅 Token 与 `CF-WS` 服务端不动**），重启后订阅瞬间从 30+ 条瘦身至 **仅 3~4 条纯净核心协议**：

```bash
curl -fsSL https://raw.githubusercontent.com/sixgod-Code/vps-pure-proxy-deploy/main/scripts/disable-dun-public-cfip.sh | sudo sh
```

验收方式：拉取你的 `/sub` 或 `/clash` 订阅，确认仅剩 `Reality`、`AnyTLS`、`CF-WS`（及可选 `Hy2`），**零 `优选-*` 垃圾条目**。

### 第 4 步：接入 OpenClash（清晰协议命名模板）

参考 [`templates/openclash-pure-vps-provider.yaml`](templates/openclash-pure-vps-provider.yaml)，利用 Mihomo 原生 `override.proxy-name`，把晦涩的主机名自动转换成一眼看懂的中文协议标签（同时完全不再需要 `exclude-filter` 过滤垃圾）：

```yaml
proxy-providers:
  GCP俄勒冈-直连:
    type: http
    url: "https://cdn.your-domain.example.com/YOUR_SUB_TOKEN/clash"
    path: /etc/openclash/proxy_provider/gcp_oregon.yaml
    interval: 43200
    override:
      client-fingerprint: chrome
      udp: true
      proxy-name:
        - pattern: ".*-Reality$"
          target: "🇺🇸 GCP俄勒冈-Reality(原生抗封)"
        - pattern: ".*-AnyTLS$"
          target: "🇺🇸 GCP俄勒冈-AnyTLS(原生低延迟)"
        - pattern: ".*-CF-WS$"
          target: "🇺🇸 GCP俄勒冈-CF-WS(默认回源)"
```

> 💡 **避坑提示**：节点名中请避免出现 `直连`、`拒绝`、`备用` 字样（改用 `原生`），否则容易被 OpenClash 主配置里 `所有-自动 / 所有-手动` 的过滤正则 `^((?!(直连|拒绝)).)*$` 误排除。

---

## 附：GCP 永久免费机 195 GiB 防超额自动熔断守护

如果你使用的是 Google Cloud 永久免费 `e2-micro`（Standard 网络每月免费 200 GiB 出站），强烈建议顺手装上本仓库的 [`scripts/gcp-egress-guard.sh`](scripts/gcp-egress-guard.sh)，达到 **195 GiB** 自动告警并物理停机，彻底杜绝超额天价账单：

```bash
sudo apt-get update && sudo apt-get install -y vnstat jq curl bc
sudo systemctl enable --now vnstat
sudo install -m 0755 scripts/gcp-egress-guard.sh /usr/local/sbin/gcp-egress-guard.sh
echo "*/5 * * * * root /usr/local/sbin/gcp-egress-guard.sh >> /var/log/gcp-egress-guard.log 2>&1" | sudo tee /etc/cron.d/gcp-egress-guard
```

---

## 进阶：如何升级为「增强优选版」？

当你完成本项目（纯净 VPS 底座）后，想给 VPS 加上 **「本地宽带自动实测的 Top 3 香港 CF 前置入口（出口仍是你的纯净 VPS IP）」**，只需在家里 OpenWrt / ImmortalWrt 路由器上安装我们的配套增强插件：

👉 **第 2 环（增强版搭档）：[`sixgod-Code/luci-app-cfedge`](https://github.com/sixgod-Code/luci-app-cfedge)**
- 在插件的 **「模块 1：VPS 套盾优选」** 里填入本项目生成的 `CF-WS` 域名、UUID 和 Path；
- 路由器每周自动绕过代理走真实宽带测速，挑出 Top 3 香港优选 IP 自动生成独立节点集 `VPS-CF优选` 并 0 秒热重载 OpenClash；
- 还顺带支持 **「模块 2：CF-Workers 零 VPS 多国兜底」**，彻底形成三层高可用防线！

## License

MIT License
