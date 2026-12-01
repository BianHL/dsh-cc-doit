# CC_Doit · Claude 网络安全基线与自检（DSH Skill）

<p align="center">
  <img src="assets/social-preview.png" alt="CC_Doit banner" width="100%">
</p>

> 一个面向 **DeepSeek Harness (DSH)** 的 Windows 技能：把「Claude 相关流量」的出口与浏览器泄露面收紧，并做持续自检。
> 只覆盖 Claude 相关流量：不改系统 DNS、不启用 TUN、不影响国内应用直连。

[![validate](https://github.com/DD-Bear/dsh-skill-cc-doit/actions/workflows/validate.yml/badge.svg)](https://github.com/DD-Bear/dsh-skill-cc-doit/actions/workflows/validate.yml)

## 功能（S0 → S6）

| 阶段 | 命令 | 作用 |
|---|---|---|
| S0 | `scripts/cc-baseline.ps1` | 只读基线：代理、出口、DNS、IPv6、浏览器 WebRTC、桌面端 |
| S1 | `scripts/cc-claude-route.ps1` | v2rayN 中把 Claude 域名置顶走代理（apply 会重启 v2rayN） |
| S2 | `scripts/cc-browser-webrtc.ps1` | Chrome / Edge WebRTC 防泄露（disable_non_proxied_udp） |
| S3 | `scripts/cc-desktop-audit.ps1` | 官方桌面端版本 + WebRTC 代码扫描；`-Sample` 做 30 秒 UDP 抽测 |
| S3.1 | `scripts/cc-firewall-udp.ps1` | 可选兜底：桌面端出站 UDP 全阻断（需管理员） |
| S4 | `scripts/cc-verify.ps1` | 校验矩阵 → PASS / WARN / FAIL（FAIL 退出码 1） |
| S5 | `scripts/cc-schedule.ps1` | 周检计划任务（每周一 10:00 静默） |
| S6 | `scripts/cc-rollback.ps1` | 统一回滚 |

## 安装

### 方式一：作为 DSH 技能安装（推荐）

```powershell
git clone https://github.com/DD-Bear/dsh-skill-cc-doit.git "$env:USERPROFILE\.dsh\skills\cc-doit"
```

或下载 Release 中的 zip：

```powershell
Expand-Archive .\CC_Doit-*-lite.zip -DestinationPath . -Force
.\cc-doit\安装.ps1 -Force
```

### 方式二：直接使用脚本

克隆后直接运行 `scripts\*.ps1`，无需 DSH。

## 快速开始

```powershell
$SK = "$env:USERPROFILE\.dsh\skills\cc-doit"
powershell -NoProfile -ExecutionPolicy Bypass -File "$SK\scripts\cc-setup.ps1" -Action Detect
powershell -NoProfile -ExecutionPolicy Bypass -File "$SK\scripts\cc-setup.ps1" -Action Save
powershell -NoProfile -ExecutionPolicy Bypass -File "$SK\scripts\cc-verify.ps1"
```

## 兜底配置

探测优先级：环境变量 → 本地 `config.json` → 系统代理 → v2rayN 配置 → 代理环境变量 → 本地正在监听的代理客户端进程。

| 变量 | 作用 | 默认 |
|---|---|---|
| `CC_DOIT_PROXY` | 本地代理地址 | 自动检测 |
| `CC_DOIT_V2DIR` | v2rayN 目录 | 自动扫描 |
| `CC_DOIT_STATE` | 状态目录 | %LOCALAPPDATA%\CC_Doit |
| `CC_DOIT_EXPECT_COUNTRY` | 期望出口国家 | 自动 / JP |

状态目录 `%LOCALAPPDATA%\CC_Doit`：state/ logs/ reports/ backups/ config.json（不在仓库内）。

## 校验阈值（摘要）

本地代理可用 / 出口国家符合期望 / 国内直连分流 / Chrome+Edge WebRTC / Claude 域名走代理 / 专属路由规则 / Claude Code 登录 / 桌面端版本与 WebRTC 能力 / 桌面端 UDP 阻断 / TUN 状态。

## 已知限制

1. 不改系统 DNS：Claude 域名通常由代理出口解析。
2. 无 TUN：Electron 应用自行产生的非代理 UDP 无法拦截，只能检测。
3. 出口 IP 会漂移（节点固定、国家稳定）。
4. 新版桌面端可能引入 WebRTC 能力，以 S3 扫描为准。
5. 校验只证明已知泄露面已关闭，不代表平台侧的整体观测视角。
6. 路由规则自动改库依赖运行环境的 python；无 python 时输出 GUI 步骤。

## 目录

```
SKILL.md            技能入口（DSH）
安装.ps1            一键安装
scripts/            10 个 PowerShell 脚本
tests/smoke-test.ps1  包自检（解析全部脚本 + 只读基线）
```

## 免责声明

- 本项目为个人工具，与 Anthropic 无任何关联；“Claude”“Anthropic” 为其各自所有者的商标。
- 脚本会修改本地网络/浏览器/防火墙设置（部分操作需管理员权限），请先阅读脚本再执行；误用可能导致断网或应用异常，作者不承担任何责任。
- 请遵守你所在地区的法律法规以及所用服务的使用条款。
- 本项目按 “AS IS” 提供，不提供任何明示或暗示的担保。

## License

[MIT](LICENSE)
