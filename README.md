# 我的家：家庭智能控制 App

自己开发的家庭控制 App：一楼、二楼的旧安卓手机做墙上中控屏，在国外用 iPhone 远程控制。
设备都是涂鸦生态的，通过涂鸦云开放平台（中国数据中心）控制。完整需求见 [SPEC.md](SPEC.md)。

**从现在到全部能用的完整步骤**：[docs/全部步骤.md](docs/全部步骤.md)（包括买设备、安装、接通、测试，以及用不了 Claude 时怎么让 GPT 帮忙）。
**给 AI 的项目说明**：[AGENTS.md](AGENTS.md)。

## 当前进度

**第一阶段（已完成）**：界面 + 模拟数据。

**第二阶段（代码已完成，等账号配置）**：服务器（`worker/`）通过涂鸦云控制真实设备，App 填上服务器地址就能用。
涂鸦中国区不接受国外服务器直连，所以由家里的中控屏当「家里中转」（设置里的开关，安卓默认打开）：服务器签好名的请求经中控屏发给涂鸦，密钥仍只在服务器里。
配置步骤见 [docs/连接真实设备.md](docs/连接真实设备.md)。

**多端安装包（已完成）**：安卓 APK、iOS、Windows 安装包，GitHub Actions 自动构建。
从 v0.2.0 起三端改用 **Flutter**（`app/` 目录）重写，界面和功能跟之前一样，动画更流畅；`web/` 里的网页版暂时保留。
下载方法、需要配置的 Secrets 见 [docs/打包与发布.md](docs/打包与发布.md)。

- 按楼层分页（一楼 / 二楼 / 三楼），每个标签上显示这层亮着几路灯
- 灯：每一路单独开关、房间内全开 / 全关、显示状态、关掉本层所有灯、离家模式（全屋关灯，需要确认）
- 空调：开关、模式、温度、风速；显示「上次设置」，并注明红外读不到实际状态
- 电视：开关、音量、频道、静音；显示「上次指令」
- 电脑：显示插座状态和功率（据此推测电脑是否开着）；开机要二次确认，确认按钮会倒数几秒才能点；关机只给出远程桌面的提示
- 中控屏模式：大字大按钮、屏幕常亮、点一下自动全屏、2 分钟没人操作自动回到本层、设置按钮要长按才能打开
- 登录：可以选择「在这台设备上保持登录」
- 状态轮询：默认每 5 秒刷新一次，页面切到后台时暂停
- PWA：可以「添加到主屏幕」

## 界面风格

深色背景 + 半透明毛玻璃卡片 + 大圆角。顶部是问候语、日期和时间，下面按楼层分页，每层再按房间分组，组标题右侧显示这个房间亮着几路灯、空调上次的设置、电脑插座的功率。电脑上自动排成多栏，手机上是单栏。

- 灯：每一路一张卡片，用大号「关 | 开」按钮；一个房间有多路灯时多一张「全部」卡片
- 空调：电源和五种模式一排按钮，温度用「− / +」调；关着的时候点某个模式就会用这个模式开机
- 问候语后面的称呼可以在设置里填（例如「爸妈」），每台设备分开保存

**换背景图（App）**：把图片放到 `app/assets/wallpaper.jpg`，在 `app/pubspec.yaml` 的 `assets:` 下加一行 `- assets/wallpaper.jpg`，再把 `app/lib/ui/widgets/basics.dart` 里的 `wallpaperAsset` 改成 `'assets/wallpaper.jpg'`。

**换背景图（网页版）**：把图片放到 `web/public/wallpaper.jpg`，然后把 `web/src/styles.css` 开头的 `--wallpaper` 改成：

```css
--wallpaper: linear-gradient(rgba(10, 12, 20, 0.5), rgba(10, 12, 20, 0.5)), url('/wallpaper.jpg');
```

前面那层半透明黑色用来压暗图片，让文字看得清。背景图会整体模糊一次，卡片本身不做实时模糊，这样旧手机上滑动也不会掉帧。想让背景更清楚或更模糊，改 `.wallpaper::after` 里的 `blur(14px)`。

**动画（App）**：Flutter 自己的渲染引擎逐帧绘制，参考 Material 3 的强调曲线。左右划换楼层时页面跟手，松手后用临界阻尼的弹簧按手指速度滑到位，楼层标签的高亮块跟着页面位置一起走；按下按钮有轻微缩小的反馈；电脑上鼠标滚轮也是平滑滚动。iOS 打开了 120Hz 高刷。

**动画（网页版）**：参考 Material 3 的强调曲线，只动 `transform` 和 `opacity`，全部交给系统合成器，不占 JS。三层楼的页面一直都在，切换时只移动一个图层；手指左右划时页面跟手，松手后按手指的速度滑到位。iOS 打开了 120Hz 高刷（`CADisableMinimumFrameDurationOnPhone`）。

## 目录结构

```
shared/
  devices.json      设备清单（楼层、房间、涂鸦 device_id、开关路号）
  types.ts          前端和 Worker 共用的类型
web/                网页版（旧）：React + Vite + TypeScript（PWA）
  src/adapters/     适配器：types.ts 定义接口，mock.ts 是模拟数据
  src/components/   界面组件
  src/hooks/        轮询、中控屏（常亮 / 全屏 / 闲置）、本机设置
worker/             服务器：Cloudflare Worker，调用涂鸦云（密钥只在这里）
  src/tuya.ts       涂鸦 OpenAPI 签名和请求
  src/app.ts        登录、读状态、下发指令、安装助手（/setup）
app/                三端 App：Flutter（安卓 / iOS / Windows）
  lib/adapters/     适配器：adapter.dart 定义接口，mock_adapter.dart 是模拟数据，remote_adapter.dart 连服务器
  lib/ui/           界面（home_screen.dart 主界面，widgets/ 各种组件）
  tool/             编译用的小脚本
assets/icon.svg     App 图标源文件
.github/workflows/  自动打包流程
docs/               说明文档
```

## 本地预览

App（Flutter）：见 [docs/打包与发布.md](docs/打包与发布.md) 的「本地编译」，`cd app && flutter run`。

网页版需要 Node.js 20 以上。

```bash
cd web
npm install
npm run dev
```

打开终端里显示的地址（一般是 http://localhost:5173），输入任意密码登录（模拟模式）。
同一个 Wi-Fi 下的手机可以用终端里显示的 `Network` 地址打开。

- 中控屏模式：在设置里打开，或者直接打开 `http://地址/?kiosk=1&floor=f1`（二楼用 `floor=f2`）
- 模拟数据保存在浏览器里，设置里可以「重置模拟数据」
- 屏幕常亮需要 HTTPS 网址；本地用 http 打开时不会生效，部署到 Cloudflare Pages 后就可以

服务器（Worker）：

```bash
cd worker
npm install
npm test        # 用假的涂鸦服务器测试签名、登录、指令
npm run dev     # 本地运行，密钥写在 worker/.dev.vars（不会提交）
```

## 部署到 Cloudflare Pages（前端）

在 Cloudflare 控制台 → Workers & Pages → 创建 → Pages → 连接这个 GitHub 仓库：

- 根目录：`web`
- 构建命令：`npm run build`
- 输出目录：`dist`

部署后会得到 `https://xxx.pages.dev` 网址，iPhone 和中控屏都打开这个网址。

## 修改设备清单

编辑 `shared/devices.json`：

- `id`：App 内部用的，起好以后不要改
- `gangs`：开关面板的每一路，`code` 是涂鸦的路号（`switch_1`、`switch_2`…），`name` 是界面上显示的名字
- `tuyaDeviceId` / `infraredId` / `remoteId`：设备装好后打开 `服务器地址/setup` 查到再填
- `note`：备注，例如「待确认」

现在的清单是按 SPEC.md 先排的：16 个开关面板、4 台空调（所在房间待确认）、1 台电视、1 台电脑（位置待确认）。

## 安全

涂鸦的 Access ID / Secret 只放在 Worker 里（`wrangler secret put`），绝对不要写进 `app/`、`web/` 或提交到仓库。
