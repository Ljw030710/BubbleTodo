> 早期设计归档。当前工程运行步骤、模型分发与保存流程请参阅[当前实现](00A_CURRENT_IMPLEMENTATION.md)。

# 08 新建 Xcode 工程指南（新手版）

## 1. 创建前准备

- 安装能够构建 iOS 17 App 的 Xcode，并安装至少一个 iPhone Simulator runtime。
- 只在模拟器运行可以暂不配置付费开发者账号；真机运行需要在 Xcode Settings 的 Accounts 中登录 Apple Account。
- 建议把工程保存在英文短路径，例如 `Documents/BubbleTodo`。
- 先解压本交付包，但不要把 Word/PDF 或全部参考图加入 App Target。

建议标识：

| 项目 | 建议值 |
|---|---|
| Product Name | BubbleTodo |
| 中文显示名 | 泡泡待办 |
| Organization Identifier | `com.你的英文名` 或自己的反向域名 |
| Bundle Identifier | Xcode 自动组合，例如 `com.yourname.BubbleTodo` |
| Minimum Deployment | iOS 17.0 |

Bundle Identifier 准备发布后不宜随意更改，不要长期保留 `com.example`。

## 2. 新建工程

1. 启动 Xcode，选择 **Create New Project**；如果已有窗口，选择 **File → New → Project**。
2. 顶部选择 **iOS**，在 Application 中选择 **App**，不要选择 Multiplatform。
3. 填写选项：

| Xcode 选项 | 选择 |
|---|---|
| Product Name | BubbleTodo |
| Team | Personal Team；只跑模拟器可先选 None |
| Organization Identifier | 你的反向域名标识 |
| Interface | SwiftUI |
| Language | Swift |
| Storage | SwiftData |
| Testing System | Swift Testing 或当前默认 |
| Include Tests | 开启 |
| UI Tests | 建议开启 |
| CloudKit | 不开启 |

如果模板没有 Storage：选择 None 或默认值，不要改选 Core Data；后续让 Xcode AI 配置 SwiftData。

4. 保存到 `Documents/BubbleTodo` 一类英文路径。
5. 开启 **Create Git repository**，便于每个阶段保存可回退版本。
6. 等待 Xcode 索引完成。

## 3. 首次空工程运行

在加入任何文档、图片或模型前：

1. 顶部 Scheme 选择 BubbleTodo。
2. Run Destination 选择任一已安装的 iPhone 模拟器，系统为 iOS 17 或更高。
3. 点击 Run 或按 Command-R。
4. 确认默认 App 能启动且没有红色编译错误。
5. 停止运行，提交第一次 Git 版本，例如 `Initial Xcode project`。

空工程不能运行时，先解决 Xcode 组件、模拟器或签名，不要继续导入资料。

## 4. 检查 Target

选择左侧最上方工程，再选择 BubbleTodo Target：

- General → Minimum Deployments：iOS 17.0。
- Supported Destinations：首版设为 **iPhone only**；不要同时创建 iPad、Mac、watchOS 或 visionOS 目的地。
- 真机运行时，Signing & Capabilities → Automatically manage signing 开启并选择 Team。
- Capabilities 中不应出现 iCloud/CloudKit。
- 工程中不需要 EventKit 或日历权限说明。

首阶段只有 BubbleTodo、BubbleTodoTests、BubbleTodoUITests。不要现在创建 Share Extension。

## 5. 把交付文档加入 Xcode

推荐把整个 `BubbleTodo-Xcode-Handoff` 文件夹复制到工程根目录，与 `.xcodeproj` 同级。把 `ProjectDocs` 和 `ReferenceImages` 两个组加入 Xcode Project navigator，方便 Xcode AI 读取，但两者都不是运行资源：

1. 如果新版 Xcode 已自动显示该目录，不要再次拖入。
2. 否则从 Finder 分别将 `ProjectDocs` 和 `ReferenceImages` 拖到 Project navigator。
3. 选择 Create groups 或保留文件系统同步的默认方式。
4. **Add to targets / Target Membership 全部取消。**
5. 完成后选中文档，在右侧 File Inspector 再确认没有任何 Target 勾选。
6. 到 BubbleTodo Target → Build Phases → Copy Bundle Resources，确认 Markdown、JSON 示例和参考图不在列表中。

如果不希望参考图长期显示在 navigator，也可以只导入 ProjectDocs，并在阶段 2 与阶段 10 分别向 Xcode AI 附加 `泡泡待办_UI设计全览.png`、三张分组 UI 图和 `泡泡待办_动效分镜.png`。两种方式都必须保证参考图没有 Target Membership。

## 6. Target Membership 对照

| 文件 | BubbleTodo | Tests | UI Tests | 后续 Share |
|---|---:|---:|---:|---:|
| ProjectDocs `.md` | 否 | 否 | 否 | 否 |
| Contracts 示例/说明 | 否 | 否 | 否 | 否 |
| ReferenceImages | 否 | 否 | 否 | 否 |
| 运行时 Assets.xcassets | 是 | 否 | 否 | 否 |
| App Swift 文件 | 是 | 否 | 否 | 否 |
| 单元测试 Swift 文件 | 否 | 是 | 否 | 否 |
| UI 测试 Swift 文件 | 否 | 否 | 是 | 否 |
| `TodoExtractor.mlpackage` | 是 | 否 | 否 | 否 |
| 模型运行时 tokenizer/manifest/prompt | 是 | 否 | 否 | 否 |
| 分享扩展源文件 | 否 | 否 | 否 | 是 |

不要把模型加入分享扩展。扩展只负责移交图片，推理由主 App 完成。

`ProjectDocs/Contracts` 中的输入/输出 JSON Schema 是开发、训练和测试真源，首版明确不进入 Target。运行时使用“精确键集合检查 + Decodable + DateNormalizer + DraftValidator”；不要让 Xcode AI 自行增加 JSON Schema 运行时库，也不要直接把整个 ProjectDocs 打包。

## 7. 给模型预留空间

在工程中建立 `Resources/Models/Default/v1/` 分组。真实模型尚未完成时：

- 不要创建假的空 `.mlpackage`。
- 先实现 Mock 提取器。
- `Models/README.md` 和模型清单示例不加入 Target。

微调完成后：

1. 先在 Mac 上将训练文件转换并验证为 Core ML `TodoExtractor.mlpackage`。`.pt`、`.pth` 或 `.safetensors` 不能直接在 Xcode 中运行。
2. 把整个 `.mlpackage` 拖入 `Resources/Models/Default/v1/`，不要解压。
3. 选择 Copy items if needed。
4. Target Membership 只勾选 BubbleTodo。
5. 点击模型，确认 Xcode 编辑区能显示模型输入、输出和自动生成接口。
6. 如果需要 tokenizer、词表或 prompt 模板，把相同版本的运行时文件一并加入 BubbleTodo Target。
7. 不要手工把原始 `.mlpackage` 再加入 Copy Bundle Resources；Xcode 会通过 Core ML 编译流程处理。只确认 tokenizer、词表、prompt 和 manifest 等普通资源各出现一次。
8. 将 `BubbleTodo-Xcode-Handoff/Models/model_manifest.example.json` 复制到模型版本目录，改名为 `model_manifest.json`，填写真实版本与校验值并加入 BubbleTodo Target。
9. 更新模型版本清单并 Clean Build Folder，然后在真机测试。

## 8. 使用 Xcode AI

1. 打开 Xcode → Settings → Intelligence（不同版本可能使用相近名称）。
2. 按当前 Xcode 提示启用 Coding Intelligence，并登录或配置可用的模型提供方。若该面板不可用，本交付包仍可由开发者手动实施。
3. 返回工程，打开 Coding Intelligence/智能编码对话面板。
4. 附加 `00_README_XCODE_AI.md`、当前阶段文档和需要的参考图；如果文件已在 navigator 中，也要明确点名路径。
5. 第一轮只要求它阅读和检查，不要直接实现：

> 阅读 ProjectDocs/00_README_XCODE_AI.md 和当前工程。先复述产品边界，列出将创建或修改的文件，并给出本阶段验收条件；暂时不要改代码。不得增加后端、账号、CloudKit、EventKit、系统日历或网络大模型。

确认复述正确后，把 `09_XCODE_AI_MASTER_PROMPT.md` 的“通用前缀 + 阶段 0”交给它。AI 给出计划后，用户明确回复：

> 确认计划。只实施阶段 0；完成 Build、测试和总结后停止，禁止自动进入下一阶段。

后续将数字替换成当前阶段。每阶段固定循环：

1. AI 先说明计划与文件范围。
2. 只实施一个阶段。
3. Build。
4. 修复所有编译错误。
5. 运行本阶段测试与模拟器验收。
6. 总结改动与剩余风险。
7. Git 提交后再开始下一阶段。

不要一次要求 AI 实现整个 App；这样最容易产生重复文件、错误 Target 和无法定位的编译问题。

## 9. 首轮验收路径

没有真实模型时：

1. 启动 App。
2. 查看首次说明与空状态。
3. 选择 1 张测试截图。
4. 确认预览与顺序。
5. OCR 可运行；提取阶段由 Mock 返回测试待办。
6. 编辑并保存。
7. 时间轴显示正确。
8. 完成、撤销、重启后数据仍存在。

接入真实模型后：

1. 使用飞行模式和真实 iPhone。
2. 测试普通截图、单张超长截图、空聊天、取消改期和 OCR 错字。
3. 检查 JSON 契约、日期、性能、内存和取消流程。
4. 确认截图和 OCR 文本未写入持久存储。

## 10. 常见问题

### No such module SwiftData

检查最低系统是否为 iOS 17+、当前是否构建 iOS App Target、文件是否误加入分享扩展，以及对应 iOS SDK 是否安装。

### Signing requires a development team

模拟器可先运行；真机需要登录 Apple Account、选择 Personal Team，并使用唯一 Bundle Identifier。

### 模型找不到

检查 `.mlpackage` 是否完整、大小写与清单一致、Target Membership 是否为 BubbleTodo，以及 Xcode 点击模型后能否显示输入输出。

### Multiple commands produce

通常是同一资源被文件系统同步和手动引用两次。检查 navigator 重复引用和 Build Phases；移除重复引用时优先 Remove Reference，避免误删唯一源文件。

### PhotosPicker 要求整个图库权限

系统 PhotosPicker 正常情况下只提供用户选择的内容。检查 AI 是否改用了直接访问照片图库的 API或添加了不必要权限。

### 安装包突然变大

检查模型是否被重复引用、分享扩展是否错误包含模型、ReferenceImages/Word/PDF 是否进入 Target，以及旧模型版本是否仍属于主 App Target。原始 `.mlpackage` 不应被手工重复加入 Copy Bundle Resources。

### AI 擅自添加云端或日历

立即停止并回退本阶段。删除 iCloud/CloudKit/EventKit、日历权限和相关代码，再重新提供 00_README 的硬约束。

## 11. 第二阶段增加 Share Extension

只有主 App 的 PhotosPicker 流程稳定后才执行：

1. File → New → Target → Share Extension。
2. 命名为 BubbleTodoShare。
3. 主 App 与扩展选择同一 Team。
4. 两个 Target 配置同一个 App Group。
5. 扩展一次只接收 1 张图片并写入短期共享队列。
6. 主 App 消费后删除共享临时文件。
7. 模型和 OCR 不加入扩展 Target。

如果暂时不需要从分享面板导入，可以完全不创建扩展。
