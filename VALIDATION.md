# 工程验证记录

## 2026 年 12 月 26 日 · 泡泡待办 1.0（构建 2）

[测试摘录和文件摘要](DeveloperSupport/Q8/验证摘录.txt) · [下载机制](ModelDelivery/README.md) · [运行步骤](README_打开Xcode.md)

本次使用三台独立的 iPhone 17 Pro 模拟器，系统为 iOS 26.5。正式工程继续使用 `com.hygge.BubbleTodo` 与原有 SwiftData 数据库。以下结果只针对本次验证。

| 检查 | 结果 |
|---|---|
| 覆盖升级 | 在旧版手动创建一条待办，删除再撤销。覆盖安装新版并完成模型安装，最后覆盖运行 Release 模拟器构建。原记录的主键、UUID、标题和创建时间均一致 |
| 公网下载 | 从魔搭下载至 1% 后停止。第二次请求不存在的魔搭文件，收到 HTTP 404 后自动切换到 Hugging Face，下载至 1% 后停止。两站均失败时可重试或清除 |
| 完整安装 | 在升级和全新安装两条路径，用本机测试服务提供完整 1,809,488,960 字节真实权重。暂停、结束进程、重启、HTTP 206 续传、后台返回、校验及加载均通过。两台模拟器内的文件均重新计算 SHA-256，与发布清单一致 |
| 识别与保存 | 关闭本机权重服务后，从相册导入[合成截图](DeveloperSupport/Q8/ImportExample.png)，确认时间。模型结合气泡文字核对用时 15.9 秒。识别到 12 月 27 日 09:30 领取参会证、19:45 归还蓝牙音箱，排除了改期前的 12:15。编辑备注、保存、重启及重复导入后均为两条 |
| 故障恢复 | 测试服务依次返回 503、截断文件和完整权重。残缺文件未启用，重试、回退及删除备份后两条待办仍保留 |
| 回归 | 39 项单元测试、6 项常规界面测试及 6 次独立的安装、下载、识别与回退流程测试通过。快捷指令界面使用模拟输入，已核对 Release 的动作名称和标识 |
| 安装包 | iPhone arm64 Release 未签名构建通过。App 文件合计 17,103,553 字节，未签名 IPA 为 4,933,679 字节。内含运行库和许可文件，不含 GGUF、本机测试地址或实验版应用标识 |

公网两次为抽查，完整安装使用本机提供的文件。未在实体 iPhone、飞行模式或真实系统快捷指令中完整复测。单张合成图只用于验证流程。以下是早期版本的历史记录，旧版自动保存和 Core ML 配置不适用于当前主流程。

## 2026 年 11 月 24 日：建议改项与清理项（6、8–13）修改验证及真机待办（14）

- 降级中文日期/时间解析：新增 `ChineseDateParser`（支持年月日、`M月D日`、今天/明天/后天、周X/下周X、中文数字钟点与孤立时间保护），并在 `TodoExtractionService` 增加跨行前向断句拼接（修复如“周一下\n午三点前”截断）。
- 时间轴滑动操作与删除撤销：将 `TimelineView` 升级为 `List` + `.swipeActions`（左滑删除、右滑完成）+ VoiceOver 无障碍删除动作，并增加 4 秒内可恢复的“已删除待办 · 撤销”底部提示。
- Vision OCR 后台化与可取消：`VisionOCRService` 将 `VNImageRequestHandler` 移出 Swift 并发协作线程池，支持 `withTaskCancellationHandler` 即时调用 `request.cancel()`。
- 模型清单校验放宽：`ModelResourceLoader` 支持 `1.x` 协议次版本演进与 `1...20_000` 字符范围，并与 `VisionOCRService` 共享上限。
- 严格并发与 Swift 6：全工程 3 个 Target 均开启 `SWIFT_STRICT_CONCURRENCY = complete` 并升级为 `SWIFT_VERSION = 6.0`，零并发警告。
- 深色模式与本地化：新增 10 组深浅自适应 Color Set（区分普通文本 `BubbleInk` 与亮黄底深色文本 `BubbleOnYellow`），移除全部 `.preferredColorScheme(.light)` 锁定，日期显示跟随当前 Locale 并接入 `Localizable.xcstrings`。
- 资源与旧代码清理：删除重复历史展示图目录与过时的 `welcome-preview.png`，移除未发布旧版 `pending-import.json` 迁移逻辑。
- 验证结果（iPhone 17 Pro 模拟器，iOS 26.5）：**24 项单元测试全部通过**；**6 项 UI 自动化测试全部通过**（含深色模式启动、左滑删除与一键撤销恢复）；Swift 6 通用 iOS Release 构建（含 `-validate-for-store`）通过。
- 上架前待补真机验收清单（第 14 项）：
  - [ ] 真机系统快捷指令传图（含操作按钮 / 轻点背面触发）
  - [ ] 锁屏与后台状态下运行快捷指令
  - [ ] 确认页保存 / 放弃 / 中途杀进程后的真机队列恢复
  - [ ] 本地到期通知在真机锁屏准时触达
  - [ ] 真实 `TodoExtractor.mlpackage` 的准确率、推理耗时、内存峰值与真机温升

## 2026 年 11 月 24 日：必改项（1–5）与本地到期提醒（7）修改验证

- 建立 Git 初始提交基线（`chore: initial baseline`），后续每项功能独立提交。
- 欢迎页统一品牌名为“泡泡待办”，修正“日历/日历权限”不一致文案，插画日历改为当天动态月/日。
- 快捷指令与 OCR 降级改为方案 A：无动作词返回空结果、通用规则过滤群人数与界面状态栏、模型异常自动回退到 OCR 降级；降级结果进入 `ReviewView` 手动确认后再按队列 `importID` 落库，用户明确放弃时同步从队列完成移除。
- 新增 `PrivacyInfo.xcprivacy`（声明 `CA92.1` UserDefaults 访问理由）并接入正式 App Target 资源；补齐 1024×1024 无透明通道 RGB 正式 `AppIcon.png`。
- 新增 `ReminderScheduler` 本地到期提醒服务，首次为待办设置日期/时间时按需请求通知权限，支持准时 / 提前 5 / 15 / 30 分钟配置，并与增删改、完成切换、批量导入与撤销联动。
- 单元测试（iPhone 17 Pro 模拟器，iOS 26.5）：21 项通过，0 失败。
- UI 自动化测试（iPhone 17 Pro 模拟器，iOS 26.5）：5 项通过，0 失败（覆盖欢迎页启动、快捷指令说明页、OCR 降级手动确认、重复拦截与放弃出队、模拟模型输出自动保存与待核对标记/撤销）。
- 通用 iOS Release 构建（`CODE_SIGNING_ALLOWED=NO`，含 `-validate-for-store` 校验）通过。

## 2026 年 9 月 5 日：真实系统快捷指令全链路操作验证

- 环境：iPhone 17 Pro 模拟器，iOS 26.5。通过模拟器界面操作系统 App，不使用 Debug 导入按钮替代捷径传图。
- 截图来源：Safari 打开本机回环地址的虚构聊天测试页，使用 Simulator → Device → Trigger Screenshot 产生系统截屏。Safari 仅作为测试图片来源，泡泡待办仍为原生 App。
- 在系统“快捷指令”中新建“整理聊天截图”：获取最新的 1 张截屏 → 泡泡待办“整理并自动保存”，第二步输入连接第一步的“最新截屏”。
- 首次点击运行：系统唤起泡泡待办，App 显示“已自动保存 1 条待办”；无需手动确认。点击“查看单时间轴”后，测试事项出现在“待安排”，显示“待核对”。
- 不再截图，第二次运行同一快捷指令：App 显示“这张截图已整理过”“本次没有重复创建待办”；返回时间轴后，测试事项仍仅有 1 条。
- 完成后只读检查正式 App 数据目录：ShortcutImports/queue-v2.json 为 []，无遗留待处理截图。
- 已知效果限制：当前使用 Vision OCR 降级，尚未接入微调模型；本次标题显示“记得提交全链路验收材料，周一下”，存在截断，日期和时间没有自动解析，保留为待安排。本次通过的是传图、自动落盘及同图去重链路，不代表语义提取质量通过。
- 范围边界：本次运行需要用户触发快捷指令；没有验证“截图后无需任何触发就自动运行”、真机操作按钮/轻点背面、锁屏或后台行为。未连接真机，不将模拟器结果写作真机验收。

## 2026 年 9 月 5 日截图导入可靠性更新

- 精确文件指纹去重：待处理同图合并，已保存同图提示，可主动重新识别。
- OCR 自动保存的待办有持久化待核对状态；编辑页可显式清除。
- 支持成功页、最近批次及长按指定批次撤销，按 importID 处理。
- 磁盘 FIFO 队列替代旧的单张覆盖方式；读取不删除，成功关闭流程时确认清理，中断时保留并可继续。
- SwiftData 新增 ImportReceipt；回执与待办一并提交，防止中断后的重复写入。
- 15 项单元测试通过，0 失败。结果包：Test-BubbleTodo-2026.09.05_08-15-10-+0800.xcresult。
- 可靠性 UI 测试通过，覆盖编辑核对状态、重复提示、主动重新识别、撤销、中断和继续保存。布局修正后的最终结果包：Test-BubbleTodo-2026.09.05_08-25-27-+0800.xcresult。
- 普通启动到时间轴 UI 测试通过。真机系统快捷指令传图及历史数据库升级仍需真机验收。
- 技术文档位于 DeveloperSupport/ProjectDocs/截图导入可靠性技术说明.md 和同名 Word 文件。
- 最终代码的通用 iPhone Release 构建通过（CODE_SIGNING_ALLOWED=NO）；此项验证编译与链接，不包含真机签名安装。

以下为历史验证记录，涉及旧队列删除时机的描述已由上述实现替代。

验证日期：2026-07-19

- `BubbleTodo.xcodeproj` 可被 Xcode 26.6 正确读取。
- 工程包含一个 iPhone-only App Target、一个 Unit Test Target、一个 UI Test Target 与共享 Scheme：`BubbleTodo`。
- 最低部署版本为 iOS 17.0，Mac Catalyst 已关闭。
- SwiftUI App、SwiftData、Vision OCR、Core ML 接口与 App Intents/快捷指令入口均已进入正式 App Target。
- 通用 iPhone Simulator Debug 构建成功。
- `build-for-testing` 成功，App、Unit Test、UI Test 三个 Target 均完成编译和链接。
- Xcode 已成功提取 App Intents 元数据；其中包含 `OrganizeChatScreenshotIntent`、`public.image` 图片输入和自动打开 App 的配置。
- 单元测试已在 iPhone 17 Pro 模拟器执行：8 项通过，0 项失败。
- 快捷指令展示页 UI 测试已在 iPhone 17 Pro 模拟器执行：1 项通过，0 项失败。
- “手机聊天截图 → 本机 Vision OCR → 自动保存 → 单时间轴”完整 UI 流程测试已执行：1 项通过，0 项失败。
- OCR 降级规则会忽略返回箭头、人数与输入框等界面文字，并合并被气泡换行拆开的短行动句。
- UI 测试已导出“快捷指令完整流程-上/下”两张最终展示截图，位于 `DeveloperSupport/Showcase/ShortcutGuide-Final-20260719/`。
- 完整自动保存图文展示位于 `DeveloperSupport/Showcase/AutoSaveJourney-Complete-20260719/`。
- 快捷指令路径已实现为：获取最新截图 → 调用泡泡待办 → 本机 OCR/模型整理 → 自动保存有效事项 → 显示保存结果。
- App 内手动选择截图的路径仍保留确认与编辑步骤，不受快捷指令自动保存模式影响。
- 截图交接副本只暂存在 App 本地目录，读取后删除；没有后端、账号或网络上传逻辑。
- `DeveloperSupport` 与 `ModelDelivery` 没有进入 App Target；运行资源阶段仅包含 App 所需资源。
- 真实 `TodoExtractor.mlpackage` 尚未提供，因此当前未进行真实微调模型的准确率、耗时、内存和真机温升验收；模型接口与放置位置已经预留。
