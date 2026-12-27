# 泡泡待办 · 运行与升级

## 工程与安装

打开 [BubbleTodo.xcodeproj](BubbleTodo.xcodeproj)，选择 **BubbleTodo** 和 iOS 17 以上的 iPhone。按 ⌘R 运行。工程已包含 iPhone arm64 和 Apple Silicon 模拟器使用的 [llama.xcframework](Vendor/llama.xcframework)，使用 Xcode 编译，无需另装推理库或在 Mac 上启动模型服务。

- 首次安装和从旧版升级都需要先完成约 1.81 GB 模型下载。点击「下载并开始使用」，校验两份文件并实际加载成功后即可进入时间轴。可在「设置 → 管理本地模型」重新下载或恢复上一份。
- 原应用标识为 `com.hygge.BubbleTodo`，沿用原 SwiftData 存储、导入记录和快捷指令。升级时请选择同一签名团队，保留应用标识并覆盖安装。卸载会移除本地数据。单独安装的 Q8 实验版使用另一个沙盒，其待办与权重不会自动迁入。
- 真机使用前，在 BubbleTodo 目标的 Signing & Capabilities 中选择自己的团队。版本为 1.0，构建号为 2。模拟器使用 CPU，iPhone 构建使用 Metal。实际机型上的内存、耗时及后台下载仍需测试。

## 识别与保存

可从系统相册选择单张截图，或在快捷指令中把「获取最新截图」的输出交给「整理聊天截图」。首次使用快捷指令前请先完成模型安装。

| 操作 | 处理方式 |
|---|---|
| 选择私聊或群聊，确认对话和截图时间 | [时间换算](BubbleTodo/Q8/Q8Clock.swift)根据对话发生时刻理解“明天”。截图时刻用于还原当时的上下文。无法确定时关闭确认开关，手工补充日期和提醒 |
| 点击「开始识别」 | [本机模型](BubbleTodo/Q8/Q8Engine.swift)生成候选项，[Vision 文字核对](BubbleTodo/Q8/Q8Evidence.swift)辅助处理时间和改期，[过期判断](BubbleTodo/Q8/CaptureExpiry.swift)按本次识别开始时刻逐项过滤 |
| 核对并保存 | 检查发言人、取消、转交与日期。可能取消的候选默认不勾选。保存后重复导入同一截图会提示已整理 |

模型可能遗漏事项或误判人名、日期和否定词。相册截图无需上传，快捷指令的交接副本保存在本机，保存或放弃后清除，暂停后可继续处理。

## 开发验证

在工程目录执行 `bash DeveloperSupport/Q8/verify-ios.sh` 可检查未签名 iPhone Release 包。命令末尾加已启动模拟器的 UDID 可运行单元测试。真实读图单元测试需要该模拟器已安装模型。

[模型分发和回归测试](ModelDelivery/README.md) · [本次验证结果与历史记录](VALIDATION.md)
