# 如何在 iPhone 上安装泡泡待办

**这个 IPA 尚未签名。** 用 Safari 下载后，iPhone 会把它存到「文件」里。接下来需要用自己的 Apple 账户给它签名，才能在手机上打开。下面用 **AltStore Classic** 完成签名和安装，无需编译源码。

> 已经装好 AltStore Classic？请直接看[第 2 步](#download)。只有 iPhone、没有电脑？首次配置这套方案需要一台 Mac 或 Windows 电脑和数据线。

| 开始前 | 需要准备什么 |
|---|---|
| 手机 | iOS 17.0 或更新版本的 iPhone。尚未在实体 iPhone 上验证，实际可用性还取决于设备内存 |
| 电脑 | 一台能运行 AltServer 的 Mac 或 Windows 电脑，首次安装时用数据线连接 |
| 账户 | 自己的 Apple 账户。免费账户可用，签名有效期为 7 天，建议到期前刷新 |
| 网络和空间 | 1.0（构建 2）安装包约 4.93 MB。首次打开另需下载 1.81 GB 模型，建议安装 App 后仍有至少 2.1 GB 空闲空间 |

## 1. 首次配置 AltStore Classic

**电脑运行 AltServer，iPhone 使用 AltStore Classic。** 两者都从 [AltStore 官网](https://altstore.io/) 的 Classic 入口获取。此流程使用 Classic，选择下载时请看清名称。

### 在电脑上选自己的系统

| Mac | Windows |
|---|---|
| 按 [macOS 官方图文步骤](https://faq.altstore.io/altstore-classic/how-to-install-altstore-macos)下载并解压 AltServer，拖到「应用程序」后打开。图标在屏幕顶部菜单栏。 | 按 [Windows 官方图文步骤](https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows)安装指定版本的 iTunes 和 AltServer。启动 AltServer，图标在任务栏右下角。 |
| 用数据线连接并解锁 iPhone。按提示信任自己的电脑。需要无线刷新时，在访达侧边栏选择 iPhone，勾选「在 Wi-Fi 上显示此 iPhone」并应用。 | 用数据线连接并解锁 iPhone。按提示信任自己的电脑。打开 iTunes，登录并选择手机，需要无线刷新时启用「通过 Wi-Fi 与此 iPhone 同步」。 |

1. 点击电脑上的 **AltServer 图标 → Install AltStore → 你的 iPhone**。
2. 按官方工具的提示使用自己的 Apple 账户登录。等到手机桌面出现 AltStore 图标。泡泡待办不会向你索要 Apple 密码、验证码或模型站令牌，请勿把它们发送给项目作者。
3. 在 iPhone 打开「设置 → 通用 → VPN 与设备管理」，在开发者 App 下找到自己的 Apple 账户，按提示信任。只信任自己刚刚使用的账户。
4. 在「设置 → 隐私与安全性 → 开发者模式」中打开开关，按提示重启并确认。此设置会降低部分设备安全保护，请只安装来源可信的包。若没有此选项，先确认已完成电脑配对和上一步安装，再查看 [Apple 开发者模式说明](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device/)。
5. 打开手机上的 AltStore，按提示登录同一 Apple 账户。如系统询问本地网络访问权限，请允许它查找电脑上的 AltServer。

<a id="download"></a>

## 2. 在 iPhone 下载 IPA

1. 用 Safari 打开[泡泡待办最新发布页](https://github.com/Ljw030710/BubbleTodo/releases/latest)。
2. 展开 **Assets**，点击以 `.ipa` 结尾的附件。以 1.0（构建 2）为例，文件名是 `BubbleTodo-1.0-2-unsigned.ipa`。标有 `Source code` 的压缩包供开发者使用。若页面只有源码，请等待维护者上传 IPA。
3. 点「下载」。完成后在 Safari 的下载列表中查看文件位置，通常是「文件 → 浏览 → iCloud 云盘或我的 iPhone → 下载项」。保留 `.ipa` 后缀，无需解压。

如果在电脑上下载，可以用隔空投送或 iCloud 云盘把文件放到 iPhone 的「文件」中。

<details>
<summary>可选操作 · 在电脑上核对文件完整性</summary>

从同一条 Release 下载 `SHA256SUMS`，在下载目录执行下列任一命令。请按实际版本替换文件名。

**Mac 终端**

```sh
shasum -a 256 -c SHA256SUMS
```

显示 `OK` 即表示文件与清单一致。

**Windows PowerShell**

```powershell
Get-FileHash -Algorithm SHA256 .\BubbleTodo-1.0-2-unsigned.ipa
```

将 Hash 一栏与 `SHA256SUMS` 里对应的 64 位十六进制值比较，大小写不影响结果。如果不一致，请停止安装并从项目的发布页重新下载。

</details>

## 3. 在 AltStore 签名安装

1. 让电脑保持唤醒并运行 AltServer，手机保持数据线连接，或让两台设备连到能互相访问的同一 Wi-Fi。[AltServer 连接说明](https://faq.altstore.io/altstore-classic/altserver)
2. 打开 iPhone 上的 **AltStore → My Apps → 左上角「＋」**，在文件选择器里点刚下载的 `.ipa`。
3. 等待签名和安装完成。看到 **My Apps** 列表中出现「泡泡待办」且有剩余天数后，回到主屏幕打开它。

## 4. 首次打开并下载模型

[下载使用演示（MP4，1 分 18 秒）](https://github.com/Ljw030710/BubbleTodo/releases/download/v1.0.0/BubbleTodo-1.0-demo.mp4)。片头是正式版首次下载界面的模拟器截图，随后是 Q8 实验版的模拟器录屏。可跳到 00:09 看导入，00:40 看结果，01:11 看重复导入提示。

连接稳定的 Wi-Fi，点黄色的 **下载并开始使用**。先下载语言模型，再下载视觉模型。两个文件校验并加载成功后会进入时间轴。默认从魔搭下载，请求或校验失败会自动尝试 Hugging Face。网络较慢但仍在传输时会继续使用当前站点。

| 首次打开 | 自动切换备用源 | 确认待办 |
|:---:|:---:|:---:|
| <img src="images/model-setup.png" width="225" alt="首次打开，点底部黄色的下载并开始使用"> | <img src="images/model-fallback.png" width="225" alt="下载卡片显示已自动切换至 Hugging Face"> | <img src="images/review-todos.png" width="225" alt="选择两条待办，核对时间后点保存"> |

以上为模拟器截图，示例使用合成聊天内容。模型安装完成后，可在「从聊天截图生成 → 从照片中选择」导入图片，确认对话和截图时间，再点「开始识别」。核对每条待办后保存。截图识别可离线进行，**签名仍需按期刷新**。

## 5. 续签和更新

| 遇到的情况 | 怎么做 |
|---|---|
| 日常续签 | [免费账户的描述文件有效期为 7 天](https://developer.apple.com/support/compare-memberships/)。建议每隔 5～6 天连接正在运行 AltServer 的电脑，在 AltStore 的 **My Apps → Refresh All** 刷新。确认 AltStore 和泡泡待办的剩余天数都已更新。后台自动刷新可能失败。[刷新说明](https://faq.altstore.io/altstore-classic/your-altstore) |
| 泡泡待办过期打不开 | 如果 AltStore 还能打开，先连接电脑并点 **Refresh All**。如果 AltStore 也过期，用电脑的 AltServer 选择 **Install AltStore** 覆盖安装 AltStore，再刷新泡泡待办。[过期恢复说明](https://faq.altstore.io/altstore-classic/altserver) |
| GitHub 发布了新版 | 下载新版 IPA，继续使用原 Apple 账户和原签名工具，在 **My Apps → ＋** 选择新版进行覆盖安装。刷新签名不会自动下载新版。更新后先核对原有待办和模型状态。 |

**不要为了续签或更新先删除泡泡待办。** 待办保存在本机。更换签名账户、应用标识或安装工具，可能导致系统将其视作另一个 App。若出现第二个图标或提示必须卸载，请保留旧版，先核对账户和安装方式。重要事项建议另存一份。

## 常见问题

- **找不到 AltServer**　确认电脑没有休眠，检查 AltServer 是否正在运行。在公共或校园网络上可以改用数据线连接。[连接排查](https://faq.altstore.io/altstore-classic/troubleshooting-guide)
- **提示安装数量已满**　免费账户每台设备同时最多安装 3 个这类 App，AltStore 本身占用一个名额。先检查 **My Apps** 中其他应用的状态，留意本地数据。[应用名额说明](https://faq.altstore.io/altstore-classic/activating-apps)
- **模型下载中断**　重新连接网络，在下载页点「继续下载」或「重试」。检查手机可用空间。两个站点都失败时，换一个网络再试，无需重新安装 IPA。
- **模型下载完但加载失败**　先关闭占用大量内存的应用后重试。仍然失败时，请在项目 Issues 中说明 iPhone 型号、iOS 版本、泡泡待办版本和错误提示，隐去私人聊天、账户和设备标识。

本版本已通过模拟器流程验证。以上 AltStore 步骤依据官方文档整理，尚未在实体 iPhone 完成这份 IPA 的签名安装验证。
