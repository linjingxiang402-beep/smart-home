# AGENTS.md：给接手这个项目的 AI（GPT、Codex、Claude 等）看的说明

用户不懂编程，用中文交流。请**一步一步、用中文**指导，给出改好后的**完整文件内容**（用户会在 GitHub 网页上整个替换），不要只给片段。
用户的完整操作清单在 [docs/全部步骤.md](docs/全部步骤.md)，背景需求在 [SPEC.md](SPEC.md)。

## 必须遵守的规则

1. **绝不要让用户把任何密钥、密码、token 发到聊天里。** 涂鸦的 Access ID / Secret、登录密码只存在 Cloudflare 的 Secrets；签名证书等只存在 GitHub Secrets。需要时告诉用户「在哪个网页、填什么名字」，让用户自己填。
2. **涂鸦密钥只能放在服务器（worker/）里，绝对不能写进 App 或网页前端。**
3. App 界面全部是中文；面向老人：按钮大、文字清楚、危险操作（电脑开机 = 插座断电再通电）必须二次确认。
4. 改动尽量小；改完要能通过测试（见下面「怎么测试」）。

## 项目结构

```
app/      Flutter App（安卓 / iOS / Windows，共用一套代码）——现在用的就是它
  lib/main.dart              入口：读设置、选数据来源（有服务器地址 = 真实设备，没有 = 模拟数据）
  lib/adapters/              数据来源：mock_adapter（模拟）、remote_adapter（连我们自己的服务器）
  lib/relay/                 「家里中转」：家里的中控屏通过 WebSocket 连服务器，替服务器把签好名的请求转发给涂鸦
  lib/wallpaper/             自定义背景图（从相册选图，存在本机）
  lib/ui/                    界面（theme.dart 是颜色，widgets/ 是卡片、开关等组件）
  test/                      Flutter 测试
worker/   Cloudflare Worker 服务器（TypeScript）
  src/app.ts                 所有接口：登录、读状态、下发指令、/setup 安装页、/api/relay
  src/tuya.ts                涂鸦 OpenAPI 签名（HMAC-SHA256）和 token
  src/relay.ts               家里中转（Durable Object：RelayDO）
  src/guard.ts               防猜密码（Durable Object：LoginGuardDO，一小时错 10 次锁 30 分钟）
  wrangler.toml              Cloudflare 配置（KV、Durable Object、变量）
  test/                      Node 测试
shared/   App 和服务器共用
  devices.json               ★ 设备清单：楼层、房间、每个开关面板 / 红外遥控 / 插座对应的涂鸦编号
  types.ts                   设备清单的类型定义
docs/     中文使用文档（全部步骤、电工安装说明、连接真实设备、打包与发布）
web/      早期的网页版（React），已不再使用，可以忽略
```

## 数据怎么流动

```
App（iPhone / 中控屏）──登录密码换 token──▶ Cloudflare Worker（放着涂鸦密钥，负责签名）
                                              │ 签好名的请求（WebSocket）
                                              ▼
                              家里的安卓中控屏（「家里中转」，在国内）──▶ 涂鸦云（中国数据中心 openapi.tuyacn.com）──▶ 设备
```

- 为什么要中转：涂鸦中国数据中心拒绝国外 IP（错误码 2007），Cloudflare 在国外。`wrangler.toml` 里 `TUYA_VIA_RELAY = "true"` 时，服务器所有涂鸦请求都经家里中控屏转发。
- 中转只转发到 `https://*.tuyacn.com`，涂鸦密钥不会离开服务器。
- 红外（空调、电视）是单向的，App 只显示「上次设置」，状态存在 Worker 的 KV 里。
- `workers.dev` 在国内打不开，国内设备要用绑定到 Worker 的自定义域名。

## 最常见的改动：改设备清单 `shared/devices.json`

- `floors`：楼层（`id` 如 `f1`，`name` 如「一楼」）
- `devices`：每个设备一项。`id` 是 App 内部用的，**已有的不要改**；新加的起一个不重复的英文 id（如 `f2-room6`）
- 开关面板：`"type": "switch"`，填 `tuyaDeviceId`（涂鸦设备编号）；`gangs` 是每一路：`code` 是 `switch_1`、`switch_2`…，`name` 是显示名称
- 空调：`"type": "ac"`，填 `infraredId`（红外遥控器的设备编号）和 `remoteId`（遥控器里添加的空调遥控编号）
- 电视：`"type": "tv"`，同样填 `infraredId`、`remoteId`
- 电脑：`"type": "pc"`，`tuyaDeviceId` 是智能插座编号，`switchCode` 一般是 `switch_1`，`offSeconds` 是开机时断电几秒
- 编号从服务器的 `/setup` 页面「复制」得到（里面只有编号、名字、每一路的 code，没有密钥）
- 改完提交到 `main`：GitHub Actions 自动打包 App，Cloudflare 自动更新服务器。所有设备要装新版 App 才会看到变化（App 打包时会把 `shared/devices.json` 复制进去）

## 怎么测试（有电脑、能跑命令时）

```bash
# 服务器（需要 Node 22 以上）
cd worker && npm ci && npm test && npx tsc --noEmit

# App（Flutter 3.50.3）
cd app && bash tool/sync_devices.sh && flutter pub get && flutter analyze && flutter test
```

注意：
- 这个 Flutter 版本的 Material 组件在单独的包里：`import 'package:material_ui/material_ui.dart';`
- Dart 代码格式：`dart format -l 120`
- Worker 测试用 Node 直接跑 TypeScript（去掉类型的模式），所以**不能用** TypeScript 的构造函数参数属性（`constructor(private x)`）和 `enum`

## 部署和打包（都是自动的）

- **服务器**：Cloudflare Workers Builds 连着这个仓库，`main` 分支一更新就自动部署（项目 `smart-home-api`，构建命令 `cd worker && npm ci`，部署命令 `cd worker && npx wrangler deploy`）
- **App 安装包**：`.github/workflows/build.yml`，`main` 分支的 `app/`、`shared/` 有改动就自动打包；也可以在 Actions 里手动运行。结果在 Releases 的「最新构建」（tag `latest`）
  - iOS 默认是未签名的 `.ipa`，用户自己签名安装
  - GitHub 的 Apple 芯片 Mac 有时排不到机器（job 显示 cancelled、没有运行任何步骤），手动运行时把 `ios_runner` 填成 `macos-15-intel`
- 仓库是公开的（打包免费）。不要把任何秘密写进仓库

## 用到的密钥（只写名字，值都不在仓库里）

| 放在哪 | 名字 | 用途 |
|---|---|---|
| Cloudflare → smart-home-api → 变量和机密 | `TUYA_CLIENT_ID`、`TUYA_CLIENT_SECRET` | 涂鸦云项目的 Access ID / Secret |
| 同上 | `APP_PASSWORD` | App 登录密码 |
| GitHub → Settings → Secrets → Actions | `CLOUDFLARE_API_TOKEN`、`CLOUDFLARE_ACCOUNT_ID` | 备用的 GitHub 部署方式（平时用 Cloudflare 自动部署） |
| 同上（可选） | `IOS_*`、`APP_STORE_CONNECT_*`、`ANDROID_KEYSTORE_*` | App 签名，见 docs/打包与发布.md |
| GitHub → Settings → Variables → Actions（可选） | `SERVER_URL` | 打包时写进 App 的默认服务器地址 |
