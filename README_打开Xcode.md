# 泡泡待办：打开 Xcode 后怎么使用

## 1. 工程位置

当前正式 iPhone 工程位于：

```text
/Users/hygge/Desktop/BubbleTodo/BubbleTodo.xcodeproj
```

工程已经在桌面。请双击 `BubbleTodo.xcodeproj`；不要把 `.xcodeproj` 单独移出 `BubbleTodo` 文件夹，否则源码和资源路径会断开。

## 2. 第一次打开

1. 双击 `BubbleTodo.xcodeproj`。
2. 如果 Xcode 询问是否信任工程，选择 Trust/Open。
3. 等待顶部索引进度结束。
4. 顶部 Scheme 应显示 `BubbleTodo`。
5. Scheme 右边选择一个 iPhone Simulator，例如 iPhone 16/17。
6. 按 Command-R，或点击左上角三角形 Run。

第一次启动会先看到本机处理说明；点击“开始使用”进入时间轴。之后不会重复出现。

如果没有 iPhone Simulator：

1. Xcode → Settings。
2. 打开 Components 或 Platforms。
3. 下载一个 iOS Simulator Runtime。
4. 返回工程重新选择模拟器。

## 3. 当前工程可以做什么

- 手动新建、编辑、删除、完成和撤销完成待办。
- 按逾期、今天、明天、后续日期、待安排和已完成显示单时间轴。
- 使用系统 PhotosPicker 主动选择一张聊天截图。
- 在 Apple 快捷指令中提供“整理聊天截图”动作，可连接“获取最新截图”。
- 快捷指令来源会自动打开 App、本地识别并直接保存到单时间轴。
- 使用 Apple Vision 在本机 OCR。
- 进入保存前确认页并编辑候选待办。
- 使用 SwiftData 保存在这台 iPhone/Simulator 本地。
- 本地数据库无法安全打开时会明确停止保存并提供重试，不会偷偷改成重启即丢失的临时数据。
- 在设置中查看模型状态并清除本地数据。
- 已包含 `BubbleTodoTests` 和 `BubbleTodoUITests` 两个测试 Target。

## 4. 创建“最新截图转待办”快捷指令

1. 先用 Xcode 运行一次泡泡待办，让 iOS 注册 App 动作。
2. 打开 Apple“快捷指令”App，点击右上角加号。
3. 添加“获取最新截图”动作；如果系统没有该动作，请用“查找照片”，筛选截图、最新优先并限制 1 张。
4. 再添加“泡泡待办 · 整理聊天截图”。
5. 确认它的“聊天截图”输入连接了上一步的图片。
6. 将快捷指令命名为“聊天截图转待办”并保存。
7. 运行后，泡泡待办会自动打开、识别并保存；完成页显示本次保存数量。

App 内也可以打开“设置 → 查看快捷指令完整流程”。完整演示脚本位于 `DeveloperSupport/ProjectDocs/11_SHORTCUTS_SHOWCASE.md`。

## 5. 为什么模型状态显示“尚未接入”

真实微调模型尚未提供，所以工程没有制造假的 `.mlpackage`。

现在测试截图时：

1. Vision OCR 会真实运行。
2. 模型阶段会生成一条明确标注的人工确认草稿。
3. 你仍可修改并保存，用来测试完整 UI 和数据流程。

真实模型到位后：

1. 把 `TodoExtractor.mlpackage` 拖到 Project navigator 的 `Resources → Models → Default → v1`。
2. 选中 Copy items if needed。
3. Add to targets 只勾 `BubbleTodo`。
4. 从项目根目录 `ModelDelivery/model_manifest.example.json` 复制一份，改名为 `model_manifest.json`。
5. 把所有 `replace-*` 改为真实版本、输入 feature 名和输出 feature 名。
6. 将真实 `model_manifest.json` 加入 `v1` 并勾 `BubbleTodo` Target。
7. tokenizer、词表或 prompt 只有模型确实需要时才一起加入 Target。
8. Product → Clean Build Folder，再运行。

不要把 `.pt`、`.pth` 或 `.safetensors` 直接加入 Xcode；需要先转换为 Core ML `.mlpackage`。

## 6. 真 iPhone 运行

1. 用数据线或无线调试连接 iPhone。
2. 在 Xcode → Settings → Accounts 登录 Apple Account。
3. 选择左侧蓝色工程图标 → Targets → BubbleTodo → Signing & Capabilities。
4. 勾选 Automatically manage signing。
5. Team 选择你的 Personal Team。
6. 如果 Bundle Identifier 冲突，把 `com.hygge.BubbleTodo` 改成自己的唯一标识。
7. 顶部 Destination 选择你的 iPhone，按 Command-R。

## 7. 资料文件的规则

- `DeveloperSupport/ProjectDocs`、`Contracts` 和 `ReferenceImages` 只供阅读。
- 它们没有加入 App Target，也不会打包进 App。
- 整屏参考图不能作为运行 UI；界面使用 SwiftUI、系统控件和命名颜色资源。
- `ModelDelivery` 只存模型说明和清单示例，也没有加入 Target。

## 8. 第一次建议验收

1. 首次启动阅读本机处理说明并点击“开始使用”。
2. 点击“手动新建”，保存一条待办。
3. 关闭并重开 App，确认待办仍存在。
4. 设置日期与时间，检查时间轴分组。
5. 点击圆圈完成，再点击撤销。
6. 点击“从聊天截图生成”，选择一张清晰截图。
7. 如截图含“明天/下周六”，在预览页确认对话日期，再开始识别。
8. 确认 OCR 能到达确认页；编辑降级草稿并保存。
9. 打开设置，确认模型状态与本地数据数量。
10. 按 Command-U 运行单元测试和界面启动测试。

快捷指令补充验收：

1. 在快捷指令中确认能搜索到“整理聊天截图”。
2. 运行“获取最新截图 → 整理聊天截图”。
3. 确认 App 自动打开并直接开始本机识别。
4. 确认无需点击保存即可看到“已自动保存 N 条待办”。
5. 点击“查看单时间轴”，确认新事项已出现。

## 9. 发布前仍需补充

- 正式 iOS App Icon；当前 AppIcon 是空占位，会产生开发警告但不影响代码验证。
- Apple Developer Team 与最终 Bundle Identifier。
- 真实 `.mlpackage`、manifest 及真机性能测试。
- App Store 隐私信息、发布截图与 TestFlight 验收。
