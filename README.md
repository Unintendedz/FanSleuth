# FanSleuth（风扇侦探）

FanSleuth 是一款原生 macOS 菜单栏 App。它监测风扇转速，在转速快速上升时保存此前 20 秒的 CPU、GPU 与进程负载，并立即显示最可能的原因。

![macOS 15+](https://img.shields.io/badge/macOS-15%2B-black)
[![GPL-3.0-or-later](https://img.shields.io/badge/license-GPL--3.0--or--later-blue)](LICENSE)

## 功能

- 显示每组风扇的实时 RPM、GPU 利用率和系统热状态。
- 将 Chrome、Arc 等 App 的辅助进程合并到所属 App。
- 根据 20 秒证据窗口计算 CPU 平均值、峰值和 GPU 线索。
- 风扇加速时显示桌面诊断卡片，并保存最近 30 次记录。
- 提供灵敏、标准、安静三档阈值和手动分析。
- 支持登录时自动启动。

标准档触发条件：20 秒内上升至少 700 RPM，并达到 2500 RPM。

## 安装发布版

发布版支持 Apple Silicon，要求 macOS 15 或更高版本。

1. 打开 [Releases](https://github.com/Unintendedz/FanSleuth/releases/latest)，下载 `FanSleuth-v1.0.0-macos-arm64.zip`。
2. 解压后将 `风扇侦探.app` 拖入“应用程序”。
3. 右键点击 App，选择“打开”。
4. 点击菜单栏里的风扇图标；需要常驻监测时，开启“登录时自动启动”。

发布版使用本地临时签名。macOS 若继续拦截，可进入“系统设置 → 隐私与安全性”，点击“仍要打开”。确认安装包来自本仓库 Releases 后，也可执行：

```sh
xattr -dr com.apple.quarantine /Applications/风扇侦探.app
open /Applications/风扇侦探.app
```

## 从源码构建

安装 Apple Command Line Tools：

```sh
xcode-select --install
```

构建并启动：

```sh
git clone https://github.com/Unintendedz/FanSleuth.git
cd FanSleuth
./build-app.sh
open .dist/风扇侦探.app
```

构建脚本会生成 Release 版本并进行本地临时签名。完整 Xcode 可以缺席。

## 使用方法

FanSleuth 启动后常驻菜单栏：

- 菜单栏数字表示两组风扇的平均 RPM。
- “当前最忙”显示实时 CPU 排名；100% 代表占满一个 CPU 核心。
- “立即分析当前负载”适合风扇已经处于高转速时使用。
- 自动事件会列出最可能原因、置信度、CPU 平均值与峰值。

风扇具有热惯性。FanSleuth 会保留进程已经结束或降载前的证据，并把它计入本次归因。

## 数据与权限

FanSleuth 使用普通用户权限读取 Apple SMC 和 IOKit 数据。运行期间的监测数据留在本机，App 本身不发起网络请求。

历史记录保存在：

```text
~/Library/Application Support/FanSleuth/events.json
```

GPU 百分比来自系统整体利用率。macOS 提供的普通权限接口缺少完整的进程级 GPU 账单，因此 FanSleuth 会结合 GPU Helper、Renderer、WindowServer 和同期 CPU 负载给出带置信度的推断。

## 验证

运行核心行为检查：

```sh
swift run FanSleuthCoreChecks
```

检查覆盖风扇触发与重新武装、进程合并、20 秒归因窗口、GPU 线索、SMC 数值解码和首次默认灵敏度。

## 许可证

Copyright © 2026 [Unintended](https://github.com/Unintendedz).

本项目采用 [GNU General Public License v3.0 or later](LICENSE)，SPDX 标识为 `GPL-3.0-or-later`。

商业使用和销售均受许可。你向他人分发 FanSleuth、修改版或二进制时，需要提供对应源码、保留 `Unintended` 的版权声明，并按 GPLv3 或更高版本授权。公司内部使用和内部修改可以保留在公司内部。

## 第三方代码

SMC 读取布局和调用流程参考 [MacThrottle](https://github.com/angristan/MacThrottle) 与 [Stats](https://github.com/exelban/stats)。两者的 MIT 许可文本收录在 `Packaging/ThirdPartyNotices.txt`，发布版也会将它们打包进 App。
