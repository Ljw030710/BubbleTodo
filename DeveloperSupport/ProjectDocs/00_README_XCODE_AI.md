> 早期设计归档。当前工程运行步骤、模型分发与保存流程请参阅[当前实现](00A_CURRENT_IMPLEMENTATION.md)。

# BubbleTodo（泡泡待办）Xcode AI 交付说明

> 文档版本：1.0.0  
> 产品形态：iPhone 原生 App、纯本地、单时间轴 TodoList  
> 建议最低系统：iOS 17.0  
> 技术栈：SwiftUI + SwiftData + PhotosUI + Vision + Core ML

## 1. 给 Xcode AI 的第一条规则

先完整阅读本目录的全部 Markdown 与 `Contracts` 中的 JSON，再开始修改工程。不得只看效果图猜测产品逻辑。

必须遵守以下硬约束：

1. 不创建后端、账号、登录、网络同步或埋点。
2. 不接入 EventKit，不申请系统日历权限，不写入 Apple 日历。
3. 不启用 CloudKit；用户待办只保存在本机 SwiftData。
4. 截图只能由用户通过系统照片选择器选择，或在后续版本通过分享扩展主动分享；App 不得尝试后台读取其他 App 的屏幕。
5. 默认识别链路为“截图 → Vision OCR → 内嵌模型提取结构化待办”。
6. 微调模型必须通过可替换的适配层接入。模型尚未放入工程时，App 仍需使用 Mock 提取器完成 UI 开发和测试。
7. 模型输出严格遵守 `Contracts/model_output_schema.json`，禁止把模型原始字符串直接写入 SwiftData。
8. 所有模型结果先进入“确认待办”页面，用户可编辑、删除后再保存。
9. UI 使用原生 SwiftUI 容器、动态字体、系统语义颜色和 SF Symbols；不得把整屏 PNG 当作运行界面。
10. 每个实施阶段完成后先 Build 并修复错误，再进入下一阶段。

## 2. 阅读顺序

1. `01_PRODUCT_SPEC.md`
2. `02_UI_SPEC.md`
3. `03_MOTION_SPEC.md`
4. `04_TECH_ARCHITECTURE.md`
5. `05_MODEL_INTEGRATION.md`
6. `06_DATA_AND_PRIVACY.md`
7. `Contracts/APP_DATA_DICTIONARY.md`
8. `Contracts/model_input_schema.json`、`model_output_schema.json` 与示例
9. `07_ACCEPTANCE_CHECKLIST.md`
10. `08_XCODE_PROJECT_SETUP.md`
11. `09_XCODE_AI_MASTER_PROMPT.md`

## 3. MVP 用户流程

```text
首次启动/时间轴首页
  → 选择 1 张聊天截图
  → 截图预览与顺序确认
  → 本地 OCR
  → 本地小模型生成待办 JSON
  → 规则校验与日期规范化
  → 用户确认、编辑、删除
  → 保存到 SwiftData
  → 单时间轴查看、完成、撤销、编辑或删除
```

## 4. Xcode AI 应创建的工程分组

```text
BubbleTodo/
├── App/
├── Core/
│   ├── DesignSystem/
│   ├── Utilities/
│   └── Errors/
├── Domain/
│   ├── Models/
│   ├── Protocols/
│   └── Validation/
├── Features/
│   ├── Onboarding/
│   ├── Timeline/
│   ├── ScreenshotImport/
│   ├── Recognition/
│   ├── Review/
│   ├── TodoEditor/
│   └── Settings/
├── Services/
│   ├── Photos/
│   ├── OCR/
│   ├── Extraction/
│   └── ModelRuntime/
├── Persistence/
├── Resources/
│   └── Models/
├── ProjectDocs/              # 本交付文档；不加入 App Target
└── BubbleTodoTests/
```

目录是职责边界，不要求为每一行都创建空文件。先建立可编译的最小骨架，再逐步填充。

## 5. 实施顺序

`09_XCODE_AI_MASTER_PROMPT.md` 是唯一权威实施路线；下表与它保持相同编号。不得自行交换阶段。

| 阶段 | 目标 | 完成标志 |
|---|---|---|
| 0 | 工程审计 | 空工程可在模拟器运行，Target/Capability 正确 |
| 1 | 工程骨架与导航 | 6 个页面骨架可到达并可编译 |
| 2 | 设计系统与静态 UI | 参考图由原生 SwiftUI 重建 |
| 3 | Domain 与 Mock 流程 | 无真实模型也能到确认页 |
| 4 | SwiftData | 手动待办重启后仍存在 |
| 5 | PhotosPicker 与单图预览 | 可选、替换和取消 1 张图片 |
| 6 | Vision OCR | 飞行模式下得到可检查文本 |
| 7 | 模型契约与校验 | 输入/输出契约与错误测试通过 |
| 8 | 真实 Core ML 模型 | 模型输出经严格校验后进入确认页 |
| 9 | 确认页与时间轴规则 | 选择、编辑、保存、排序完整 |
| 10 | 动效与无障碍 | Reduce Motion、动态字体、VoiceOver 通过 |
| 11 | 隐私与发布加固 | 无网络、无截图残留、真机稳定 |
| 12 | Share Extension（可选） | 用户主动分享单张图片可进入主 App |

## 6. 交付边界

本交付包是开发规范，不是可执行源码。`ReferenceImages` 是视觉参考；`Models` 是模型放置说明；`ProjectDocs` 才是 Xcode AI 的主要上下文。
