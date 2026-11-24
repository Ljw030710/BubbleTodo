# 当前工程实现状态

本文件描述已经生成的 `/Users/hygge/Desktop/BubbleTodo`，优先于仍以“从空工程开始”为前提的操作段落。

## 已实现

- 单一 iPhone App Target：`BubbleTodo`，iOS 17+，iPhone-only。
- SwiftUI 单时间轴、手动新增/编辑/删除/完成/撤销。
- SwiftData 本地持久化。
- PhotosPicker 单图导入。
- Vision 本机 OCR。
- 保存前 Review 与草稿编辑。
- 严格模型 JSON 解码、日期/时间校验和最多 8 条限制。
- Core ML manifest 驱动加载边界。
- 设置、隐私说明、模型状态与清除本地数据。
- 首次本机处理说明、持久库失败恢复页及 Reduce Motion/VoiceOver 适配。
- 对话日期锚点确认、可放弃 Review、失败可重试的编辑/批量保存。
- `BubbleTodoTests` 单元测试 Target 与 `BubbleTodoUITests` 启动测试 Target。
- App Intents 快捷指令入口“整理聊天截图”，接收上一动作传入的一张图片并自动打开 App。
- 快捷指令专用自动流程：本机 OCR/模型整理后，将有效事项直接保存到单时间轴，并显示保存结果。
- App 内设置页的快捷指令入口、完整流程说明与可直接打开“快捷指令”App 的系统按钮。
- App 内手动导入仍保留结果确认与编辑，不会被自动保存模式替换。

## 尚未提供

- 真实 `TodoExtractor.mlpackage` 和真实 `model_manifest.json`。
- 正式 App Icon。
- Share Extension。
- App Store 签名与发布资料。

## 模型加载说明

`05_MODEL_INTEGRATION.md` 推荐在模型接口冻结后使用 Xcode 自动生成 wrapper。当前工程因为真实 feature 名尚未知，先使用 `CoreMLRawModelRunner` + `model_manifest.json` 动态指定模型名、输入 feature 和输出 feature；这样真实模型到位前仍能编译。

模型稳定后可继续保留此实现，也可以切换到自动生成的 `TodoExtractor` wrapper。切换时必须同时更新 `CoreMLRawModelRunner`、manifest 的 `runtime_loading` 和相关测试，不允许同时维护两套不一致入口。

## 验证

详见项目根目录 `VALIDATION.md`。当前 App 已完成构建、App Intents 元数据提取、7 项单元测试与快捷指令展示页 UI 测试。
