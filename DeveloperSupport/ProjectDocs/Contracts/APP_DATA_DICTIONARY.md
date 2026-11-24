# App 数据字典

模型输出与 App 持久化字段必须分开。模型只产生四个业务字段；App 自己补充身份、状态、来源和审计字段。

## TodoDraft（确认前，内存）

| 字段 | 类型 | 来源 | 规则 |
|---|---|---|---|
| title | String | 模型/用户 | 必填，去除首尾空白，1～60 字符 |
| date | Local Date? | 模型/用户 | ISO `YYYY-MM-DD`；可空 |
| time | Local Time? | 模型/用户 | 24 小时 `HH:mm`；可空；date 为空时必须为 null |
| note | String? | 模型/用户 | 可空，最多 120 字符 |
| validationIssues | 内存数组 | App | 不进入模型和 SwiftData；驱动确认提示 |
| sourceDraftIndex | Int | App | 保留结果顺序，仅本次会话使用 |

## TodoItem（SwiftData）

| 字段 | 类型 | 可空 | 来源与说明 |
|---|---|---:|---|
| id | UUID | 否 | App 生成；唯一 |
| title | String | 否 | 用户确认后的标题 |
| dueDay | String | 是 | 本地日历日，严格 `YYYY-MM-DD`；保持跨时区不变 |
| dueTimeMinutes | Int | 是 | 0～1439；例如 17:00 = 1020；dueDay 为空时必须为空 |
| note | String | 是 | 用户确认后的备注 |
| isCompleted | Bool | 否 | 默认 false |
| completedAt | Date | 是 | 完成时由 App 写入；撤销时清空 |
| createdAt | Date | 否 | App 写入 |
| updatedAt | Date | 否 | 每次编辑写入 |
| sourceType | String/Enum | 否 | `picker`、后续 `share` 或 `manual` |
| modelVersion | String | 是 | 截图来源保存实际模型版本；手动创建可空 |
| importID | UUID | 是 | 同批识别结果共享；仅用于排错/撤销，不关联原图 |

实现可使用可持久化枚举或原始字符串，但不能让存储层依赖模型生成的枚举文本。

## 不应持久化

- 原始截图和缩略图。
- OCR 全文或每个文字框。
- 模型 prompt、token、隐藏状态或完整原始输出。
- 聊天参与人列表、conversation_id、topic。
- 系统相册的内部 asset identifier。

## 排序派生值

“逾期、今天、明天、待安排”属于查询/展示分组，不是独立持久字段。根据当前本地日、dueDay、dueTimeMinutes 和 isCompleted 计算，避免跨天后数据失真。ISO dueDay 可以按字符串排序；同一天中 dueTimeMinutes 有值的项目先按数值升序，无时间项目排在后面。

## 日期注意

MVP 不使用一个绝对 `Date` 同时表示“日历日”和“具体时刻”，否则仅日期项目可能显示成 00:00 或跨时区错天。dueDay + dueTimeMinutes 采用“浮动本地墙上时间”语义：用户旅行后仍显示最初确认的日期与钟点，不自动做时区换算。

逾期规则：

- dueDay 早于今天且未完成：逾期。
- dueDay 等于今天且 dueTimeMinutes 早于当前本地分钟：逾期。
- dueDay 等于今天且 dueTimeMinutes 为空：当天始终不算逾期，第二天才进入逾期。
- dueDay 为空：进入“待安排”，永不自动判定逾期。

如果未来增加系统通知、旅行时区换算或日历同步，需要单独设计迁移字段，不能偷偷把现有浮动时间当作绝对时间。
