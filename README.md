# Quoton · 触控栏 AI 用量仪表盘

<p align="center">
  <img src="docs/media/quoton-cover.jpg" alt="Quoton：Every token counts. 每一份用量，尽在掌握。" width="900">
</p>

把带 Touch Bar 的 MacBook Pro 变成 Codex、Kimi 与 Magpie 用量的实时仪表盘。触控栏常驻额度与 Token 数据，菜单栏面板下钻到供应商、模型、Credits、余额和完整热力图。

📦 [下载安装](#安装下载) · 📖 [功能介绍](#功能介绍) · 🖥️ [界面预览](#界面预览) · 🔗 [数据来源](#数据来源) · ✨ [让 AI 帮你上手](#让-ai-帮你上手)

> 需要一台带物理触控栏的 MacBook Pro。应用使用私有 `DFRFoundation` API；发布包由开发者证书签名，但未经过 Apple 公证，首次启动需手动确认。

## 选一种使用方式

| 你想做什么 | 从这里开始 |
| --- | --- |
| 只想在触控栏查看 Codex 额度 | [下载安装](#安装下载)，打开即用 |
| 同时查看 Kimi 或 Magpie Token 数据 | 先在本机运行 Magpie，再于「显示」中选择栏位 |
| 查看完整供应商与模型明细 | 点击菜单栏状态图标，打开面板总览 |
| 接入千问 Token Plan | 在面板中粘贴一次官方控制台 Cookie，只写入钥匙串 |
| 查看 DeepSeek 余额 | 在面板中保存自己的官方 API Key |
| 不熟悉配置，想让 AI 带着操作 | [AI 上手](#让-ai-帮你上手) |

## 功能介绍

- **触控栏额度条**：Codex 5 小时与 7 天剩余额度，可选 Kimi 额度、Magpie 月套餐与今日 Token。
- **Quoton 面板**：点阵 `QUOTON` 标识、供应商账本、额度环、今日模型、实时信号、历史和设置页面。
- **完整用量热力图**：按 7 天、30 天、90 天或 1 年切换；悬停日期格显示本地日期、星期与 Token。
- **多源数据**：Codex、Magpie、Kimi、千问 Token Plan 与 DeepSeek 分别展示，不把不同货币或额度硬凑成一个总值。
- **显示配置**：菜单栏、触控栏和面板分别选择供应商、顺序与指标；设置写入本机自己的偏好。
- **系统联动**：ChatGPT/Codex 启动时显示触控栏，完全退出时隐藏；唤醒后重新检查状态。
- **失败保留**：旧数据可继续显示并明确标记过期；缺失与未知值不会被伪造成 0 或 100%。

## 界面预览

以下图片使用**固定模拟数据**渲染，不是维护者或任何用户的真实账户截图。

![Quoton 面板模拟数据预览](docs/media/quoton-panel-synthetic.png)

![Quoton 触控栏模拟数据预览](docs/media/quoton-touchbar-synthetic.png)

![Quoton 实拍机身与触控栏合成预览](docs/media/quoton-touchbar-real-composite.png)

![Quoton 整机产品渲染预览](docs/media/quoton-device-mockup.png)

实拍合成图使用 Wikimedia Commons 的 MacBook Pro 机身照片，按原图透视换入 Quoton 触控栏模拟 UI。[素材与许可说明](docs/media/ATTRIBUTION.md)

维护者已在真实 Touch Bar Mac 上确认真机触控栏与菜单栏显示、页面切换和交互正常。自动系统截图没有捕获到有效触控栏画面，因此这里不把黑屏截图当作硬件验收证据，也不虚构硬件照片。

## 安装下载

### 安装前准备

- 一台带物理触控栏的 MacBook Pro，Intel 与 Apple Silicon 均可。
- macOS 11 或更高版本；开机自启需要 macOS 13 或更高版本。
- 实时 Codex 额度建议安装 ChatGPT/Codex 桌面端；读取失败时会回退到 app-server 和本机会话日志。
- Magpie 可选。未运行时，Codex 仍有回退数据源，Magpie/Kimi 专属数据可能暂不可用。

### 安装步骤

1. 从 [Releases](https://github.com/JasonBeam/quoton/releases) 下载 `Quoton.zip` 与 `SHA256SUMS.txt`。
2. 校验下载包：

   ```bash
   shasum -a 256 Quoton.zip
   ```

3. 解压后将 `Quoton.app` 放入 `/Applications`。
4. 退出旧版进程，首次启动时 **Control-点击 → 打开**，接受未公证签名。
5. 如果触控栏被其他应用占用，点击菜单栏图标并选择「重新显示 Touch Bar」。

不需要辅助功能权限，不安装 Claude hooks，不修改 Codex 配置，也不会自动安装 LaunchAgent。应用可按需加入 macOS 登录项。

为保留已有钥匙串授权、偏好和缓存，内部 Bundle Identifier 仍是 `app.quotastrip.QuotaStrip`，可执行文件仍名为 `QuotaStrip`；正常界面、应用显示名与发布包名称均为 **Quoton**。

## 让 AI 帮你上手

可以直接复制这段：

```text
我想使用 Quoton（Mac 触控栏 AI 用量仪表盘）：
https://github.com/JasonBeam/quoton
请先阅读当前 README 和 docs/releases。
我的机器是【填写 MacBook Pro 型号和 macOS 版本】，是否带物理触控栏【是/否】。
我想接【Codex / Magpie / Kimi / 千问 Token Plan / DeepSeek 余额】。
请先确认机型和系统条件，再给出逐步安装、显示配置和排错步骤。
不要索取或读取我的 API Key、Cookie、钥匙串、Codex 会话文件或 Magpie 私有配置。
每一步说明操作位置和预期结果；未经验证的步骤要明确标注。
```

AI 是可选助手，不能代替物理触控栏、签名或第三方接口验收。

## 注意事项

- **仅适用于带触控栏的 MacBook Pro**，无触控栏的 Mac 无法显示额度条。
- **未上架、未公证**：首次启动需要 Control-点击 → 打开。
- **私有系统 API**：未来 macOS 更新可能改变触控栏行为。
- **Magpie/Kimi 依赖本机服务**：服务未运行或接口变更时，对应卡片可能显示过期或暂无数据。
- **未知数据保持未知**：应用不会把接口缺失值伪造成 0、100% 或不存在的余额。
- **隐私**：Codex 会话与 Magpie 数据只在本机读取；千问 Cookie、DeepSeek Key 只存 macOS 钥匙串，不进入仓库、日志或发布包。

## 验证到哪一步

- 通用 Intel + Apple Silicon 构建、开发者签名与 `codesign --verify --deep --strict` 已通过。
- 源代码、面板、供应商解析、透明度和交互测试已通过；Touch Bar 配置布局覆盖 1–6 个栏位及 70 项宽度与状态检查。
- 维护者已在本机真实 Touch Bar Mac 上确认新名称候选可运行，触控栏与菜单栏显示正常。
- 尚未用 Quoton 安装覆盖当前生产版本；下载者首次替换后应检查触控栏栏位、登录项和钥匙串授权。
- 不同 macOS 版本、第三方接口、Codex 账户切换与长期运行仍取决于实际环境。

## 数据来源

- **Codex 额度**：优先 Magpie 本机只读接口；失败后回退 Codex app-server 的 `account/rateLimits/read` 和 `~/.codex/sessions`。
- **Magpie 用量**：本机只读接口及缓存、历史文件；统计包含输入、输出、缓存读与缓存写字段。
- **Kimi Code**：读取 Magpie 暴露的有效额度窗口；临时错误时可显示上次有效窗口并标记过期。
- **千问 Token Plan**：用户主动粘贴一次官方控制台 Cookie 后，只向官方控制台域名执行只读额度查询；Cookie 不可用时由 Magpie 本机额度兜底。
- **DeepSeek**：仅在用户主动保存官方 API Key 到钥匙串后查询余额。

界面按 20 秒节奏刷新，请求串行执行并使用缓存，避免重叠请求。

## 从源码构建

```bash
git clone https://github.com/JasonBeam/quoton.git
cd quoton
./build.sh
```

构建需要 Xcode 与命令行工具。完成后会在 `/tmp/Quoton.app` 生成 Intel + Apple Silicon 通用应用。

## 许可与致谢

源代码按仓库中的 MIT License 发布。Codex、Magpie、Kimi、千问与 DeepSeek 的名称和图标归各自权利人所有，仅用于标识数据来源。
