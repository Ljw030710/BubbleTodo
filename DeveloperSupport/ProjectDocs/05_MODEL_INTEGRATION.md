> 早期设计归档。当前工程运行步骤、模型分发与保存流程请参阅[当前实现](00A_CURRENT_IMPLEMENTATION.md)。

# 05 本地微调模型接入

## 1. 推荐方案

对这个 MVP，最稳定且最节省模型压力的链路是：

```text
聊天截图
  → Apple Vision 负责识别文字
  → 微调小模型只负责理解文字、合并改期、提取行动项
  → 输出极简 JSON
```

这样模型不必同时学习聊天 UI 视觉、OCR 和日期结构化，也更容易缩小体积、量化和测试。若未来已有成熟的图片直接输入多模态模型，只需增加另一种 `TodoExtractionEngine`，其输出契约保持不变。

## 2. 输入契约

模型输入由 App 组装，并严格遵守 `Contracts/model_input_schema.json`：

- `contract_version`：固定输入协议版本。
- `conversation_anchor_datetime`：对话语义的锚点时间，不是截图导入时间。
- `anchor_source`：截图可见日期、用户确认、照片元数据或导入时间降级。
- `anchor_reliable`：锚点是否足以解析“明天/下周”等相对日期。
- `imported_at`：用户本次导入时间，仅用于区分处理时刻，不得替代对话锚点。
- `timezone`：例如 `Asia/Shanghai`。
- `locale`：例如 `zh-Hans-CN`。
- `image_count`：MVP 固定为 1。
- `ocr_text`：单张截图整理后的聊天文本，最多 6000 个 Unicode 字符。

示例见 `Contracts/model_input_example.json`。

若用户只确认“对话发生日”而没有具体时刻，App 以该日当地 12:00 组成 `conversation_anchor_datetime`，并标记 `anchor_source = user_confirmed`；这个 12:00 只用于相对日期计算，不写入待办时间。

不要要求模型从系统时间或文件名猜基准日期。锚点不可靠时，模型不得解析相对日期，应输出空日期/时间并把原始表达放入 note，交给用户确认。

## 3. 输出契约

模型只输出一个 JSON 对象：

```json
{
  "items": [
    {
      "title": "确认排片并购买电影票",
      "date": "2026-07-15",
      "time": null,
      "note": "阿哲负责；具体时间未说明"
    }
  ]
}
```

字段只有 `title`、`date`、`time`、`note`。不得输出 Markdown 代码围栏、解释文字或隐藏推理过程。正式约束见 `Contracts/model_output_schema.json`。

App 负责生成 UUID、完成状态、创建时间、更新时间、来源、模型版本和数据库字段；模型不要生成这些内容。

## 4. 训练样本规则

每条训练样本包含规范输入与规范输出，重点覆盖：

- 明天、后天、周三、下周六、月底等相对日期。
- 对话发生日与导入日相差多天，以及锚点可靠/不可靠两种情况。
- 改期、取消后重新约定，只保留最终有效计划。
- 一个聊天中包含多个独立行动项。
- 有日期无时间、有时间无明确日期、完全无日期。
- “下午”“晚一点”等模糊时间。
- 说话人承担不同任务。
- OCR 错字、断行、消息重复、时间戳混入文本。
- 单张长截图在 6000 字符上限内的裁剪策略。
- 没有任何行动项时输出空数组。
- 恶意或无关文本不能诱导模型输出契约外内容。

训练集、验证集和测试集应按对话拆分，不能把同一对话的改写版本分到不同集合造成数据泄漏。

## 5. 评估指标

至少分别统计：

- JSON 可解析率。
- 契约完全符合率。
- 待办标题匹配率。
- 日期准确率。
- 时间准确率。
- 取消/改期处理准确率。
- 多任务召回率。
- 空任务误报率。
- 设备端耗时、峰值内存和模型包体积。

不能只看自然语言相似度。日期错一天即视为错误，非法 JSON 也视为整条失败。

首个 Release 候选的明确门槛：固定冻结测试集上的 JSON 可解析率与契约完全符合率均为 100%；日期准确率、时间准确率、取消/改期处理准确率分别不低于 95%；无行动项样本的误报率不高于 2%。未达到时继续使用 Mock/手动流程，不发布真实模型开关。之后如调整门槛，必须在版本说明中记录理由和同一测试集对比。

## 6. Core ML 导出要求

- 最终交付优先使用 `TodoExtractor.mlpackage`，由 Xcode 编译为设备优化资源。
- 源文件名、Xcode 生成的 wrapper 名、输入/输出 feature 名、adapter ID、tokenizer 和辅助文件必须固定并写入模型清单。
- 尽量采用转换工具支持的 8 位或 4 位量化；量化后重新评估日期与 JSON 指标。
- 模型应在支持的真实 iPhone 上测试，不能只验证 Mac 或模拟器。
- 若模型需要自定义算子、外部动态库或运行时，请在接入前停止实施并重新评估；MVP 默认不接受静默增加复杂运行时。

模型体积和内存不是固定平台上限。本项目建议把“模型包不超过约 150 MB、典型单次推理峰值额外内存不超过约 500 MB”作为第一轮工程目标，并以目标设备实测结果决定是否继续压缩，而不是把建议值当成发布保证。

## 7. Xcode 中的模型空间

开发阶段：

1. 工程先使用 `MockTodoExtractionEngine`，确保没有模型也能编译。
2. 在 `Resources/Models/` 保留模型位置，不创建假的 `.mlpackage`。
3. 微调完成后把 `TodoExtractor.mlpackage` 拖入该组。
4. 勾选主 App Target 的 Target Membership。不要手工把原始 `.mlpackage` 再塞进 Copy Bundle Resources；Xcode 会通过 Core ML 编译流程处理它。
5. 打开模型文件检查 Xcode 显示的输入、输出和自动生成接口。本项目首选使用 Xcode 自动生成的 `TodoExtractor` wrapper 加载，不按 `.mlpackage` 扩展名在 Bundle 中查找源文件。
6. tokenizer、词表、prompt 和 manifest 等普通伴随资源才在 Copy Bundle Resources 中各出现一次；开发用 JSON Schema 不进入 App Target。
7. 更新 `model_manifest.json` 中的版本、输入/输出 feature 名、adapter ID、契约版本和逐资源校验值；Release 不允许保留 `replace-*` 占位值。
8. 切换依赖组装，让发布构建使用 DefaultTodoExtractionEngine + CoreMLRawModelRunner；Preview/UI Test 仍使用 Mock。

Apple 的 Core ML 集成流程会把项目中的模型编译为设备优化资源并加入 App Bundle。模型替换后必须 Clean Build Folder，再在真机验证。

## 8. 适配层要求

模型边界分为三层，不允许合并成一个既返回字符串又返回草稿的模糊接口：

- `RawModelRunner`：输入版本化模型请求，输出原始字符串或运行错误；Core ML 只实现这一层。
- `ModelOutputDecoder`：检查精确键集合并严格解码，输出契约对象。
- `TodoExtractionEngine`：调用前两层和日期/草稿校验，对业务层只输出 `TodoDraft` 数组或结构化错误。

`TodoExtractionEngine` 的业务接口要求：

- 输入：符合 `model_input_schema.json` 的 ExtractionRequest。
- 输出：`TodoDraft` 数组或明确错误。
- 不访问 SwiftData。
- 不控制导航。
- 不显示 UI。
- 可取消，且不会在取消后回调写入旧页面。

CoreMLRawModelRunner 负责 tokenizer、模型推理和原始输出；Decoder 与 Validator 不属于 Core ML 层。业务层只接收草稿，因此更换模型架构不会影响页面。

## 9. 解析与安全

- 只接受完整 JSON 对象；不从解释文字中用正则“捞”字段。
- `additionalProperties` 必须拒绝，避免模型悄悄改变协议。
- 输入中的 timezone 与 anchor 时间偏移必须能够由 Foundation 校验；不一致时请求无效，先让用户重新确认锚点，不能把矛盾输入交给模型。
- `date`、`time` 逐项验证；`date = null` 时 `time` 必须同时为 `null`。若模型给出孤立时间，整条输出视为契约错误，不自动猜日期；原始时间信息只能由模型放入 `note`。
- 对超过 8 条、超长字段或未知键严格拒绝，不静默截断、丢弃或改写模型语义。
- 模型输出永远是不可信输入；必须经过 Decoder 和 Validator。
- 失败时保留用户选择的截图预览直到用户决定重试或退出，但不写入永久存储。

## 10. 发布前替换清单

- [ ] 模型文件名为 `TodoExtractor.mlpackage`。
- [ ] Target Membership 正确。
- [ ] 模型清单版本已更新。
- [ ] 输入输出名称与适配器一致。
- [ ] 100% 测试样本输出可解析 JSON。
- [ ] 空结果、单张长截图、超过 6000 字符、中文 OCR 错字均已测试。
- [ ] Release 的 manifest 不含 `replace-*`、空哈希或未知 feature 名。
- [ ] 飞行模式下完整流程成功。
- [ ] 真机性能和内存符合目标。
- [ ] App 内模型版本可在设置页查看。
- [ ] 删除 Mock 切换开关或保证发布构建不会误用 Mock。
