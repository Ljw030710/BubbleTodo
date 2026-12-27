# 当前工程实现状态

BubbleTodo 1.0（构建 2）面向 iOS 17 及以上的 iPhone。当前设计以[运行说明](../../README_打开Xcode.md)、[模型分发](../../ModelDelivery/README.md)和[验证记录](../../VALIDATION.md)为准。本目录其他文件保留早期设计与历史接口。

- 使用 SwiftUI、SwiftData 和原有的单时间轴、手动编辑、提醒、删除与撤销功能，应用标识为 `com.hygge.BubbleTodo`。
- [启动入口](../../BubbleTodo/App/BubbleTodoApp.swift)先检查已安装模型。初次使用完成双源下载和本机加载后进入时间轴。
- [识别入口](../../BubbleTodo/Features/Import/ImportFlowViewModel.swift)使用 MiniCPM-V 4.7 1B V4 Q8 和 Apple Vision。旧 Core ML 合约仍供历史测试参考，正式识别使用 GGUF，不需要手动添加 mlpackage 或 manifest。
- 快捷指令继续使用「整理聊天截图」，导入后需用户确认时间和待办。回归测试的模拟结果仅在 Debug 开启相应测试参数后可用。
- 在 iPhone 分发前还需完成签名与真机验证。模型下载不需要 App 内保存平台令牌。
