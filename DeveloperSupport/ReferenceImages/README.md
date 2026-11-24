# ReferenceImages

这些 PNG 是给开发者和 Xcode AI 的视觉参考，不属于运行时 App Target。

- `泡泡待办_UI设计全览.png`：6 个核心页面的整体风格与信息结构。
- `泡泡待办_动效分镜.png`：4 组关键动效的关键帧。
- `泡泡待办_UI_1.png`、`UI_2.png`、`UI_3.png`：便于放大查看的分组页面。

交互判定：S03 的单张截图就是 MVP 正式范围；首版不做多图排序。正式页面文案、Sheet/Navigation 呈现、确认页选择规则和编辑页 Toolbar 以 `ProjectDocs/02_UI_SPEC.md` 为准，参考图中的旧文案或重复保存按钮不应照抄。

正确使用：在实现对应页面时附加给 Xcode AI，并同时附加 `02_UI_SPEC.md` 或 `03_MOTION_SPEC.md`。

错误使用：把整屏 PNG 加入 Assets.xcassets，再用一个 Image 覆盖页面。这样无法适配动态字体、深色模式、点击、返回手势和不同设备宽度。
