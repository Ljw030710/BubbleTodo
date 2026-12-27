# 第四版 Q8 模型分发

## 首次安装

[Q8Delivery.swift](../BubbleTodo/Q8/Q8Delivery.swift) 内置两个公开下载地址，Debug 模拟器与 Release 真机使用同一优先级。无需令牌。链接固定到同一组文件的特定提交，程序不会动态跟随仓库最新版本。

| 顺序 | 模型仓库 | 固定修订 |
|---|---|---|
| 1 | [魔搭 ModelScope](https://www.modelscope.cn/models/iolzyy/BubbleTodo-MiniCPM-V-4_7-1B-V4-Q8-GGUF) | 6bcb5972465b737fda4f3aa7518a99c7d99861d1 |
| 2 | [Hugging Face](https://huggingface.co/Hygge030710/BubbleTodo-MiniCPM-V-4_7-1B-V4-Q8-GGUF) | 7873081ffac77976c32cdc849dffe59824b4bad7 |

- 每次新安装或重新下载都先访问魔搭。网络请求失败、HTTP 错误、来源检查不通过、文件大小或 SHA-256 不一致时，本次安装的剩余请求切到 Hugging Face。前一份校验通过的文件仍可复用。只要连接还在传输，网速偏慢本身不会触发换源。
- 在同一下载源内，暂停与重启会保留当前站点、Wi-Fi 偏好和系统提供的断点信息。换源时丢弃上个站点的断点，当前文件从头下载。两站都失败会提示重试并保留已校验文件。主动取消、存储失败及本机初始化失败不会导致换源。后台会话在无网络时可能等待网络恢复。
- 系统后台下载器自动处理 HTTPS 重定向。移动下载文件前会检查最终主机与指定平台匹配，再按 [Q8Package.swift](../BubbleTodo/Q8/Q8Package.swift) 的固定字节数和摘要逐个验证。不会把签名临时 URL 写到工程配置中。
- 手填的 HTTPS 目录保持独立，不会自动切到公共站点，最终地址须与请求相同。恢复默认下载源后重新开始下载即可。
- 限本机测试时，使用 Debug 模拟器并加上启动参数 `-Q8LocalFixture`，在工程根目录运行 `python3 DeveloperSupport/Q8/serve-model.py --weights /path/to/gguf`。目录中应包含下表的两个真实文件。可加 `--fail-once --corrupt-once` 模拟一次 503 和一次截断。不要在正式分发配置里使用回环地址。

| 文件 | 字节 |
|---|---:|
| v4-Q8_0.gguf | 1,081,517,984 |
| mmproj-MiniCPM-V-4_7-1B-Q8_0.gguf | 727,970,976 |

安装位置为应用沙盒下的 `Library/Application Support/Q8Models`。只有通过校验和真实加载的文件才会写入启用记录。每次启动核对文件类型、长度和修改时间，正常启动不联网。下载中可暂停，重启后点击继续。后台传输由 iOS 调度，强制结束 App 时系统可能取消正在运行的任务。

## 重新下载与回退

「设置 → 管理本地模型」支持重下、恢复及删除上一份备份。重新下载时保留当前模型，因此需要更多可用空间。失败时当前模型仍可用。下载已暂停或失败时可以清除未完成文件。模型目录不加入 iCloud 备份，模型操作与待办数据库分离。

## 模拟器复测

[Q8FirstLaunchTests](../BubbleTodoUITests/BubbleTodoUITests.swift) 内的场景有各自的初始状态。用 Xcode 的测试导航器单独运行相应方法。测试期间在独立模拟器操作，避免污染日常数据。

| 模拟器名称 | 方法与前置条件 |
|---|---|
| 泡泡待办 - 正式版公网抽查 | 空白安装，运行 `testPublicDownloadStartsAndSwitches`，两个站点分别收到至少 1% 后暂停并清除。备用路径让魔搭请求一个不存在的文件，以触发真实 404 |
| 泡泡待办 - 正式版公网主站、泡泡待办 - 正式版公网备用 | 各用新的模拟器，分别运行 `testOnlineModelScope`、`testOnlineFailover`。每个用例完整下载约 1.81 GB |
| 泡泡待办 - 正式版本机验证 | 首先运行 `testBothMirrorsFail`。再启动本机服务，加 `--mbps 92`，运行 `testInstall` 检查暂停与继续。停止服务后，把[合成截图](../DeveloperSupport/Q8/ImportExample.png)加入相册，运行 `testOfflineJourney`，需要空时间轴，测试日期要与样本匹配。最后改用 `--fail-once --corrupt-once` 启动服务并运行 `testRepairAndRollback` |

独立的界面回归用例可用 Debug 模拟器的内存数据库。Release 不包含本机服务地址、模拟故障参数或内存时间轴开关。

## 可选的独立权重更新

首次安装始终以程序内固定的 V4 Q8 文件为基准。以上两个固定地址只分发 V4。首装后的独立更新清单尚未配置，按需另设受信任的 HTTPS 目录和验签公钥。配置公钥后，管理页显示「检查模型更新」。仅支持兼容相同图像输入、词表、指令格式和解码策略的 V4 修订。更改运行库及模型结构需要新应用版本。

1. 发布方持有独立的 Ed25519 私钥，保存在工程、仓库及托管目录之外。把新权重放在空的版本目录，如 `r2/`，保持文件名和顺序不变。
2. 执行 `xcrun swift DeveloperSupport/Q8/sign-update.swift <32字节私钥文件路径> 2 <r2目录路径>`，生成签名清单。将输出的公钥配置到 `Q8Source.updateKey`。签名私钥始终由发布方保管。
3. 上传版本子目录中的权重。发布前先验证两个文件，再把生成的 `current.json` 放到 HTTPS 根目录。客户端拒绝无效签名，并且只提供更高修订号给用户确认。相同文件可通过硬链接复用，切换前重新验证。
4. 在实机测试下载、断网续传、存储不足、系统杀进程、模型初始化、更新和回退。上架前还需要准备上游授权声明并核对隐私说明。

[旧版 Core ML 设计](旧版-CoreML说明.md) 为历史参考，当前 Q8 路径使用 GGUF。
