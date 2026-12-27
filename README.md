<h1 align="center">泡泡待办 · BubbleTodo</h1>

<p align="center">从一张中文聊天截图里，找出最后约定好、仍然需要你做的事。</p>

<p align="center">
  <a href="https://github.com/Ljw030710/BubbleTodo/releases/latest">下载 IPA</a> ·
  <a href="docs/install-ipa.md">安装图解</a> ·
  <a href="https://github.com/Ljw030710/BubbleTodo/releases/download/v1.0.0/BubbleTodo-1.0-demo.mp4">演示视频（1 分 18 秒）</a> ·
  <a href="docs/model/README.md">模型训练与实验</a> ·
  <a href="https://github.com/Ljw030710/wechat-dataset-generator">合成数据生成器</a>
</p>

> “明天上午交表，下午买电池。” 后面又说 “表不用交了。”
>
> 泡泡待办要保留的是 **明天下午买电池**。如果时间或责任人不确定，可以在保存前修改或取消勾选。

<p align="center">
  <a href="https://github.com/Ljw030710/BubbleTodo/releases/download/v1.0.0/BubbleTodo-1.0-demo.mp4"><img src="docs/images/demo-preview.webp" width="820" alt="演示片段。聊天里归还音箱的时间从 12:15 改到 19:45，核对后保存两条待办，重复导入没有新增记录。点击下载完整视频。"></a>
</p>

**[下载完整演示 · MP4 · 1 分 18 秒 · 5.03 MB](https://github.com/Ljw030710/BubbleTodo/releases/download/v1.0.0/BubbleTodo-1.0-demo.mp4)**

片头用 1.0 版模拟器截图展示首次下载和自动换源，略去了下载等待。随后是 Q8 实验版模拟器的原速录屏，使用合成聊天截图演示改期识别、编辑保存和重复导入。

<details>
<summary>查看首次下载、核对待办和时间轴截图</summary>

<p align="center">
  <img src="docs/images/model-setup.png" width="28%" alt="首次下载本地模型">
  <img src="docs/images/review-todos.png" width="28%" alt="多事项确认与编辑">
  <img src="docs/images/timeline.png" width="28%" alt="保存后按时间排列的两条待办">
</p>

以上为模拟器中的合成示例。

</details>

从相册或「整理聊天截图」快捷指令导入私聊、群聊截图。模型下载后，截图识别和待办存储均在 iPhone 本机完成。

## 在 iPhone 上安装

**[查看 IPA 安装图文指南（Mac / Windows）](docs/install-ipa.md)**

需要 iOS 17 及以上的 iPhone 和一台电脑。在 [Releases](https://github.com/Ljw030710/BubbleTodo/releases/latest) 的 **Assets** 下载 `.ipa` 附件。未签名 IPA 需要用户自行签名。

1. 首次使用请在电脑安装 AltServer，并按指南把 **AltStore Classic** 安装到手机。之后在 iPhone 打开 **AltStore → My Apps → ＋**，选择已下载的 IPA。
2. 首次打开点「下载并开始使用」，预留至少 2.1 GB 可用存储。默认仅 Wi-Fi，从[魔搭](https://www.modelscope.cn/models/iolzyy/BubbleTodo-MiniCPM-V-4_7-1B-V4-Q8-GGUF)下载，遇到请求或文件校验错误时自动改用 [Hugging Face](https://huggingface.co/Hygge030710/BubbleTodo-MiniCPM-V-4_7-1B-V4-Q8-GGUF)。不需要模型站账号。
3. 导入截图并核对时间。确认每条待办的标题、责任人和提醒时间，勾选后保存。此后可离线识别。

免费 Apple 账户需在签名到期前刷新，建议每 5～6 天连接电脑，在 **My Apps → Refresh All** 中查看剩余天数。更新前请保留旧 App，避免丢失本机待办。[Apple 账户限制](https://developer.apple.com/support/compare-memberships/) · [AltStore 刷新说明](https://faq.altstore.io/altstore-classic/your-altstore)

## 模型是怎样训练的

使用 **MiniCPM-V 4.7 1B** 直接读取气泡位置、消息顺序和文字。训练采用 [Createdate](https://github.com/Ljw030710/wechat-dataset-generator/tree/e279e38cd7ae9e41d36bd20f7a8d819e8b0bda80) 生成的中文聊天截图与单一标准 JSON。最终模型继承了 1,228 张不同截图、2,520 条训练输入、316 次参数更新。

| 难点 | 设计 |
|---|---|
| “取消交表”容易把买电池也删掉 | 固定前文，只改最后的决定。第四阶段用 24 组、每组 7 张图，覆盖取消一件、改期和增加事项等变化 |
| 容易输出空列表或只写第一件 | 冻结视觉部分，只微调语言模型 48 处 LoRA，共更新约 0.183% 的参数。对写出首项、追加下一项的关键位置分别使用 2 倍和 3 倍损失权重 |
| 旧截图里的“明天”容易被顺延 | 用发言日解释相对日期，先还原截图当时的约定，再按实际导入时间逐件移除过期项。Apple Vision 辅助核对明确的动作和时刻 |

![同一张图在不同时间导入，依次保留两件、一件和零件待办](docs/model/figures/timeline.png)

### 实验结果与边界

| 同一批合成输入 | V4 Q8 直接输出 | V4 Q8 组合流程 |
|---|---:|---:|
| 正例中成功返回至少一件待办 | 46/56 | **55/56** |
| 事项数量、日期和时刻全部正确 | 27/56 | **49/56** |
| 无待办却误建 | 4/42 | **0/42** |
| 两批全部取消案例中仍误建 | 7/12 | **3/12** |

**49/56 只衡量数量和时间。** 标题语义尚未独立人工评分。取消专项仍有误建，保存前请逐项核对。结果来自开发期合成数据，尚无真实聊天准确率和实体 iPhone 性能结论。

[训练架构、损失曲线与量化取舍](docs/model/README.md) · [逐条计分](docs/model/metrics/scores.csv) · [复算脚本](docs/model/check_metrics.py) · [合成与评测工具](https://github.com/Ljw030710/wechat-dataset-generator)

## 从源码运行

打开 [BubbleTodo.xcodeproj](BubbleTodo.xcodeproj)，选择 BubbleTodo 方案，运行到 iPhone 或 Apple Silicon 的 iPhone 模拟器。

[Xcode 运行和升级说明](README_打开Xcode.md) · [模型分发](ModelDelivery/README.md) · [工程验证](VALIDATION.md)

内置推理库为 [llama.cpp b11998](Vendor/llama-LICENSE)。首次运行另行下载 [MiniCPM-V 4.7 1B 微调版 V4 Q8](Vendor/MiniCPM-LICENSE) 的两份 GGUF 权重，合计 1,809,488,960 字节。
