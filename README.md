<h1 align="center">泡泡待办 · BubbleTodo</h1>

<p align="center">从中文聊天截图里，找出最后约定好、仍然需要你做的事。</p>

<p align="center">
  <a href="https://github.com/Ljw030710/BubbleTodo/releases/latest">下载 IPA</a> ·
  <a href="docs/install-ipa.md">安装图解</a> ·
  <a href="docs/model/README.md">模型训练与实验</a>
</p>

> “明天上午交表，下午买电池。” 后面又说 “表不用交了。”
>
> 泡泡待办要保留的是 **明天下午买电池**。

- **本机识别**：模型下载后可离线使用，截图和待办都留在 iPhone 上。
- **理解上下文**：结合前后文处理改期、取消和转交，按对话时间换算“明天”，并移除已过期的事项。
- **确认后才保存**：每条待办都可以先修改或取消勾选，重复导入同一张截图会提醒。
- **两种导入方式**：从相册选择，或使用「整理聊天截图」快捷指令。

## 演示视频

https://github.com/user-attachments/assets/11b58a6b-68e2-4be9-a5eb-9c30f23a0cb8

1 分 18 秒：00:09 导入截图 · 00:40 核对待办 · 00:51 保存 · 01:11 重复导入提示。画面来自模拟器，使用合成聊天截图。

<details>
<summary>查看截图</summary>

<p align="center">
  <img src="docs/images/model-setup.png" width="28%" alt="首次下载本地模型">
  <img src="docs/images/review-todos.png" width="28%" alt="核对并编辑识别出的待办">
  <img src="docs/images/timeline.png" width="28%" alt="保存后按时间排列的待办">
</p>

</details>

## 安装

需要 iOS 17 及以上的 iPhone、一台 Mac 或 Windows 电脑，以及至少 2.1 GB 可用空间。

1. 按[安装图解](docs/install-ipa.md)在电脑上装好 AltServer，再把 AltStore Classic 装到手机。
2. 下载[最新 IPA](https://github.com/Ljw030710/BubbleTodo/releases/latest)，在手机的 **AltStore → My Apps → ＋** 中选择它，用自己的 Apple 账户签名安装。
3. 打开 App，点「下载并开始使用」，等待约 1.81 GB 的模型下载完成。

免费 Apple 账户的签名 7 天到期，建议每 5～6 天刷新一次。**续签或更新时不要先删除 App，否则本机待办会丢失。**

## 准确率与局限

1.0 版在合成聊天截图上的开发期测试结果：

| 测试内容 | 结果 |
|---|---:|
| 有待办的截图，数量、日期和时刻全部正确 | 49/56 |
| 没有待办的截图，误建待办 | 0/42 |
| 事项已全部取消的截图，仍误建待办 | 3/12 |

标题含义没有单独评分，也还没有真实聊天和实体 iPhone 上的测试结果，保存前请逐条核对。

模型由 MiniCPM-V 4.7 1B 微调而来，训练截图由[合成数据生成器](https://github.com/Ljw030710/wechat-dataset-generator)制作。训练方法、完整对照和复算脚本见[模型文档](docs/model/README.md)。

## 从源码运行

用 Xcode 打开 [BubbleTodo.xcodeproj](BubbleTodo.xcodeproj)，选择 BubbleTodo 方案，运行到 iPhone 或 Apple Silicon Mac 上的模拟器。推理库已内置，模型在首次打开时下载。

[运行与升级说明](README_打开Xcode.md) · [模型分发](ModelDelivery/README.md) · [工程验证](VALIDATION.md)

第三方许可：[llama.cpp](Vendor/llama-LICENSE) · [MiniCPM](Vendor/MiniCPM-LICENSE)
