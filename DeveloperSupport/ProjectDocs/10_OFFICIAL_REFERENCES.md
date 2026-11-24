# 10 Apple 官方核对入口

实现过程中优先核对 Apple 官方文档，不依据博客中的旧版菜单或权限说法。

- [Creating an Xcode project for an app](https://developer.apple.com/documentation/xcode/creating-an-xcode-project-for-an-app)
- [Building and running an app](https://developer.apple.com/documentation/xcode/building-and-running-an-app)
- [SwiftUI](https://developer.apple.com/documentation/swiftui)
- [SwiftData：Preserving your app’s model data across launches](https://developer.apple.com/documentation/swiftdata/preserving-your-apps-model-data-across-launches)
- [PhotosPicker](https://developer.apple.com/documentation/photosui/photospicker)
- [Vision：Recognizing Text in Images](https://developer.apple.com/documentation/vision/recognizing-text-in-images)
- [Core ML：Integrating a Core ML Model into Your App](https://developer.apple.com/documentation/coreml/integrating-a-core-ml-model-into-your-app)
- [Human Interface Guidelines](https://developer.apple.com/design/human-interface-guidelines/)
- [Human Interface Guidelines：Motion](https://developer.apple.com/design/human-interface-guidelines/motion)
- [Human Interface Guidelines：Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility)

注意：Vision 在较新系统中提供了新的 Swift API，而本项目最低系统为 iOS 17。Xcode AI 实现时应选择能覆盖 Deployment Target 的 API，并将具体 Vision 调用封装在 OCRService，避免页面依赖某一版本的 API。

