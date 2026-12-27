> 早期设计归档。当前工程运行步骤、模型分发与保存流程请参阅[当前实现](00A_CURRENT_IMPLEMENTATION.md)。

# 09 Xcode AI 分阶段主提示词

每次只复制一个阶段给 Xcode AI。阶段开始前附上相关规范文件；阶段结束必须 Build、测试并汇报，不允许自动继续下一阶段。

## 通用前缀（每次都附加）

> 你正在实现 iPhone App“BubbleTodo/泡泡待办”。先阅读 ProjectDocs/00_README_XCODE_AI.md 和本阶段涉及的规范。项目必须纯本地：无后端、无账号、无网络大模型、无 CloudKit、无 EventKit、无系统日历。使用 SwiftUI、SwiftData、PhotosUI、Vision 和可替换的 Core ML 模型适配层。不要把整屏参考 PNG 当作运行 UI。先列出计划修改的文件和验收条件，确认后才实施；每次只完成当前阶段。

## 阶段 0：工程审计

> 检查当前 Xcode 工程的 Platform、Deployment Target、Interface、Language、Storage、Targets、Capabilities 和 Build Phases。只报告问题并给出修正计划，不实现功能。确认 ProjectDocs 以及已经导入 navigator 的 ReferenceImages 不属于 App Target，确认工程未启用 CloudKit/EventKit。最后给出空工程 Build & Run 的验收步骤。

## 阶段 1：工程骨架与导航

> 按 00_README 的目录边界建立最小工程骨架，根部只使用一个 NavigationStack。为 6 个核心页面创建可编译的占位视图并连通导航：首次说明、单时间轴、截图预览、本地识别、确认待办、待办编辑。不要实现 OCR、模型或数据库。完成后 Build 并说明如何逐页进入。

## 阶段 2：设计系统与静态 UI

> 阅读 02_UI_SPEC，并查看 ReferenceImages/泡泡待办_UI设计全览.png 与三张分组 UI 图；如果它们不在 navigator，先让我手动附加，不能跳过图片上下文。建立命名颜色、语义排版、间距、卡片和按钮规范，用原生 List、Form、Toolbar、PhotosPicker 占位和 SF Symbols 重建 UI。不要使用整屏图片，不写固定状态栏，不创建底部 TabBar。加入空、加载、错误和内容状态的 Preview。完成后验证动态字体与深色模式并 Build。

## 阶段 3：Domain 与 Mock 完整流程

> 建立 TodoDraft、TodoItem 所需的数据边界和 TodoExtractionEngine 抽象，并实现仅用于开发/Preview/UI Test 的 Mock 提取器。先不接真实模型。让选图后的占位输入能够进入确认页、编辑候选项并回到时间轴的内存数据流程。不要持久化截图/OCR。完成后 Build 和测试。

## 阶段 4：SwiftData

> 阅读 Contracts/APP_DATA_DICTIONARY.md。配置本地 SwiftData ModelContainer 和 Repository，使手动新增、编辑、删除、完成、撤销、排序与重启持久化工作。不要配置 CloudKit。模型草稿只有在用户点击保存后才写入；批量保存失败时保留草稿。加入内存容器单元测试，然后 Build。

## 阶段 5：PhotosPicker 与预览

> 实现用户主动选择 1 张图片的 PhotosPicker 流程、大图预览、换一张、删除和取消。系统选择器必须单选；多图合并不在 MVP 范围。不要直接访问整个照片库，不添加不必要的权限，不创建后台截图监控。图片只存在于本次导入会话。完成后测试正常图片、超长图片、取消和不可读图片并 Build。

## 阶段 6：Vision OCR

> 实现可取消的 OCRService 与单图预处理。OCR 在后台任务运行并整理截图内的文本阅读顺序。识别阶段向 UI 报告真实状态，不伪造百分比。OCR 文本不写入 SwiftData 和日志。加入固定测试图片或 fixture，覆盖无文字、超长截图和中文断行，然后 Build。

## 阶段 7：模型契约与校验

> 读取 Contracts/model_input_schema.json、model_output_schema.json、示例和 05_MODEL_INTEGRATION。实现版本化模型输入组装、精确键集合检查、严格 JSON 解码、DateNormalizer 和 DraftValidator，但暂时继续使用 Mock 输出。Schema 只用于开发/测试，不加入 App Target。拒绝额外字段、非法日期、超过 8 条、超长字段和 time 有值但 date 无效的情况；不得静默截断，错误不得写库。加入锚点可靠/不可靠、取消、改期、空数组和非法 JSON 测试，然后 Build。

## 阶段 8：真实 Core ML 模型

> 先检查 Resources/Models 中的 TodoExtractor.mlpackage、manifest 和伴随资源，不要猜输入输出名称。使用 Xcode 自动生成的 TodoExtractor wrapper 实现 CoreMLRawModelRunner，再由 DefaultTodoExtractionEngine 组合 Decoder、DateNormalizer 和 DraftValidator；业务层不接触原始字符串。不要按 .mlpackage 扩展名在 Bundle 中查找源文件，也不要手工重复加入 Copy Bundle Resources。Preview/UI Test 保留 Mock。模型加载与推理可取消且不阻塞主线程。模型不存在或失败时允许手动添加，不得无限转圈。完成后 Build，并列出真机性能测试方法。

## 阶段 9：完整确认与时间轴规则

> 完成确认页批量选择、全选/取消全选、编辑、删除、添加、保存和放弃；实现逾期、今天、明天、后续日期、待安排、已完成的排序。日期未知不能虚构，改期结果只显示最终值。加入保存失败重试和批量插入测试，然后 Build。

## 阶段 10：动效与无障碍

> 阅读 03_MOTION_SPEC 并查看 ReferenceImages/泡泡待办_动效分镜.png；如果图片未在 navigator，先让我附加。用 SwiftUI 原生动画实现识别状态、结果出现、完成和 Undo。检测 Reduce Motion，关闭扫描线、位移、缩放和弹性并使用短淡化。补齐 VoiceOver labels、焦点、动态字体和 44pt 点击区域。不要加入整屏 GIF/视频。完成后列出 Reduce Motion 和 VoiceOver 验收结果并 Build。

## 阶段 11：隐私与发布加固

> 阅读 06_DATA_AND_PRIVACY 和 07_ACCEPTANCE_CHECKLIST。检查并移除日志中的内容数据、不必要权限、网络依赖、重复资源和旧模型。确认保存/取消后临时图片、OCR 和模型输出被清理。执行飞行模式、冷启动、后台返回、单张超长截图、强制结束后启动清扫、无任务和清除全部数据测试。不要创建 Share Extension，除非我另外明确要求。

## 阶段 12（可选）：Share Extension

> 在主 App 已稳定的前提下新增 BubbleTodoShare。扩展一次只接收用户主动分享的 1 张图片并写入 App Group 临时队列；主 App 消费后删除。不要在扩展中运行 OCR/模型，不要把 TodoExtractor 加入扩展 Target。完成后测试分享、取消、主 App 未运行、异常文件、TTL 和临时清理。

## 每阶段收尾格式

要求 Xcode AI 最后回答：

1. 新增/修改/删除了哪些文件。
2. 是否 Build 成功；若未成功，完整列出剩余错误。
3. 执行了哪些测试及结果。
4. 本阶段如何手动验收。
5. 是否新增权限、Capability、依赖或资源；若有，逐项说明。
6. 下一阶段前仍存在的风险。
