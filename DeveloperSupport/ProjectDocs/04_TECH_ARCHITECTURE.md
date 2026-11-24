# 04 技术架构

## 1. 架构目标

架构必须允许 UI、OCR、模型和持久化分别替换与测试。模型是一个实现细节，不能直接控制页面导航或写入数据库。

```text
PhotosPicker / Share Extension（后续）
  → ImagePreparationService
  → OCRService（Vision）
  → ExtractionRequestBuilder
  → TodoExtractionEngine（业务层只接收 TodoDraft）
      → RawModelRunner（Core ML 或 Mock，输出原始字符串）
      → ModelOutputDecoder（严格键集合 + Decodable）
      → DateNormalizer + DraftValidator
  → Review UI（用户确认）
  → TodoRepository（SwiftData）
  → Timeline UI
```

## 2. 模块职责

### App

- 应用入口、SwiftData ModelContainer、依赖组装。
- 首次启动标记和根 NavigationStack。
- 不在入口中执行 OCR 或模型推理。

### Domain

- `TodoItem`：持久化待办。
- `TodoDraft`：尚未保存的候选待办，纯内存。
- `ImportSession`：本次导入的临时状态，纯内存。
- `TodoExtractionEngine`：从版本化 ExtractionRequest 产生 `[TodoDraft]` 或结构化错误；业务层唯一模型边界。
- 日期规范、验证错误和排序规则。

### Features

- 页面与可观察状态按业务功能划分。
- View 只负责展示和用户意图，不直接调用 Vision/Core ML。
- Recognition 流程统一管理取消、阶段进度和错误恢复。

### Services

- `ImagePreparationService`：单张图片的方向纠正、解码尺寸限制与长图分块。
- `OCRService`：Vision OCR、文本块排序、语言配置。
- `MockTodoExtractionEngine`：没有模型时提供固定可预测结果。
- `CoreMLRawModelRunner`：只负责真实模型加载、推理与原始字符串输出。
- `ModelOutputDecoder`：先检查顶层与 item 的精确键集合，再执行 Decodable；JSON Schema 是开发/测试真源，不在运行时读取。
- `DefaultTodoExtractionEngine`：组装 RawModelRunner、Decoder、DateNormalizer 和 DraftValidator，对外只返回 `[TodoDraft]`。
- `ModelResourceLoader`：模型存在性、版本、加载错误。
- `DateNormalizer`：ISO 日期时间校验与转换。
- `DraftValidator`：字段长度、日期/时间组合、最大条数等规则。

### Persistence

- `TodoRepository` 统一插入、更新、删除、完成和查询。
- 只有用户在确认页点击保存后，TodoDraft 才转换为 TodoItem。
- 不持久化原始模型响应、完整 OCR 文本或截图。

## 3. 导入与识别流程

1. 用户选择 1 张图片。
2. App 只在内存/临时文件中读取图片，修正方向并限制推理尺寸。
3. OCR 对单图或其内部竖向分块运行；文本块按视觉阅读顺序重组。
4. ExtractionRequestBuilder 依据 `model_input_schema.json` 组装对话锚点、导入时间、时区、地区和 OCR 文本。锚点优先使用 OCR 中可验证的完整日期或用户确认值；照片元数据/导入时间只作不可靠降级并设置 `anchor_reliable = false`。
5. RawModelRunner 返回原始字符串，仅在 TodoExtractionEngine 内部可见。
6. ModelOutputDecoder 先拒绝未知键，再依据输出契约解码；解析失败视为模型错误，不从解释文字中捞字段。
7. DateNormalizer 验证日期与时间；锚点不可靠时相对日期必须保持为空并进入人工确认。
8. DraftValidator 对超过 8 条、超长字段、孤立时间和非法组合严格拒绝；不静默截断、去重或改变语义。
9. 确认页显示 TodoDraft。
10. 用户保存后一次性插入 SwiftData；成功后清除临时图片、OCR 和模型输出。

## 4. OCR 建议

- MVP 优先使用 Vision 的准确识别路径，聊天截图通常需要中文小字识别。
- 配置简体中文与英文候选语言，但运行前查询设备支持，不能假定所有版本完全相同。
- 中文 OCR 不依赖语言纠错来保证结果；模型训练数据应包含常见 OCR 错字与缺失标点。
- 保留文本行的顺序和必要换行，不需要保存每个字符的坐标。
- 单张长截图可在内部按纵向分块 OCR，但对用户仍是一张图；相邻块需要去除重叠行。
- 图片过大时生成受控推理副本；建议宽度不超过约 1600 px、总解码像素不超过约 12 MP，并以目标设备实测修正。预览仍可使用系统缩略图。
- OCR 文本超过 6000 个 Unicode 字符时不自动截断；提示用户裁剪截图或换一张，避免静默遗漏后半段约定。

## 5. 并发与生命周期

- OCR、模型加载和推理不得阻塞主线程。
- 一个 Recognition 流程只对应一个可取消任务；重复点击开始不会启动两个推理。
- 页面离开、用户取消或 App 进入需要释放资源的状态时，取消未完成任务。
- UI 状态只能从统一状态机变化：idle → preparing → ocr → extracting → validating → review / failed / cancelled。
- 模型加载可按需缓存，但出现内存压力时允许释放。

## 6. 失败降级

| 失败 | 用户看到什么 | 可继续方式 |
|---|---|---|
| 图片读取失败 | “这张图片无法读取” | 换一张或取消 |
| OCR 无文本 | “没有识别到清晰文字” | 重选或手动添加 |
| 模型资源不存在 | “本地模型尚未安装” | 使用 Mock（开发）或手动添加（发布） |
| 模型加载失败 | “模型无法启动” | 重试或手动添加 |
| JSON 不合法 | 显示识别失败，不保存任何结果 | 重试或手动添加 |
| 日期不合法 | 候选卡标记“请确认日期” | 用户编辑后保存 |
| SwiftData 保存失败 | 保留当前草稿和编辑内容 | 重试保存 |

## 7. 依赖策略

MVP 使用 Apple 系统框架，不引入第三方 SDK。任何新增依赖必须说明：为什么系统框架不能满足、离线行为、体积、隐私、许可证以及移除成本。

明确禁止：网络大模型 SDK、分析 SDK、广告 SDK、日历 SDK和未经审核的 JSON 修复库。

## 8. Share Extension（第二阶段）

先完成 PhotosPicker MVP，再增加 Share Extension。

- 扩展一次只接收用户主动分享的 1 张图片并写入本地共享导入队列。
- 主 App 和扩展需要 App Group；共享范围只包含待处理图片的短期文件与队列元数据。
- 推理优先由主 App 执行，避免扩展的时间和内存限制。
- 主 App 成功接收后立即删除共享临时文件。
- 增加扩展不能改变“无后端、无自动监控”的产品边界。

## 9. 测试边界

- Domain 与 DateNormalizer 使用单元测试。
- Repository 使用内存 SwiftData 容器测试。
- OCRService 使用固定小样图测试，不依赖用户相册。
- Mock 提取器用于 UI 测试。
- Core ML 集成测试验证模型输入输出名称、契约版本与非法 JSON。
- 真机测试模型耗时、峰值内存和温升；模拟器结果不能代表 Neural Engine 性能。
