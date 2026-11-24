# Models：微调模型放置说明

此目录是外部交付与版本说明，不要把本 README 加入 App Target。

## 推荐运行资源布局

```text
BubbleTodo/Resources/Models/Default/v1/
├── TodoExtractor.mlpackage
├── model_manifest.json
├── tokenizer.*              # 仅当模型需要
├── vocabulary.*             # 仅当模型需要
└── prompt_template.txt      # 仅当适配器需要
```

规则：

- 训练得到的 `.pt`、`.pth`、`.safetensors` 不能直接在 iPhone App 中运行。
- 先在 Mac 上转换、验证为 Core ML `.mlpackage`，再拖入 Xcode。
- `.mlpackage` 必须作为整体拖入，不要解压。
- Target Membership 只选择 BubbleTodo 主 App。
- Xcode 通过 Core ML 编译流程处理源 `.mlpackage`。当前工程使用 manifest 指定的模型名，在 Bundle 中加载编译后的 `.mlmodelc`，并使用 manifest 指定的输入/输出 feature 名；不会按源 `.mlpackage` 扩展名查找。模型接口冻结后，也可以改用 Xcode 自动生成的 `TodoExtractor` wrapper，但必须同步更新适配层和清单。
- 不要手工把原始 `.mlpackage` 重复加入 Copy Bundle Resources；只检查 Target Membership 和 Xcode 的模型元数据。
- 不要把模型加入 BubbleTodoShare、Tests 或 UI Tests。
- 模型、tokenizer、prompt 和 manifest 必须同版本。
- `ProjectDocs/Contracts` 中的 JSON Schema 是开发/测试契约，不进入 App Target；首版运行时采用精确键集合检查 + Decodable + DraftValidator。
- 模型输出必须继续符合 `ProjectDocs/Contracts/model_output_schema.json`。
- 没有真实模型时保留 Mock 提取器，不要创建无效占位 `.mlpackage`。
- Release 构建不得使用含 `replace-*`、空哈希或未知 feature 名的 manifest。

## `.mlpackage` 完整性算法

`.mlpackage` 是目录包，不能直接对目录执行普通文件 SHA-256。manifest 中的 `sha256-tree-v1` 定义如下：

1. 递归枚举包内普通文件，忽略 `.DS_Store` 和文件系统扩展属性。
2. 相对路径统一为 Unicode NFC，并使用 `/` 作为分隔符。
3. 按相对路径的 UTF-8 字节顺序排序。
4. 对每个文件原始字节计算 SHA-256，形成一行：`<文件摘要><两个空格><相对路径>\n`。
5. 按排序顺序连接全部 UTF-8 行，再对连接结果计算 SHA-256；该值写入 `integrity.digest`。

普通 tokenizer、词表或 prompt 文件使用 `sha256-file-v1`，直接对文件原始字节计算。若增加伴随资源，应在 `resources` 中逐项列出路径、算法和摘要。不要把 ZIP 的字节摘要当作模型目录摘要，因为压缩顺序和文件元数据会导致不可复现。

每次替换模型后更新下面的清单示例、清理构建缓存并在真实 iPhone 上重新验收。
