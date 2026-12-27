#!/bin/bash
# Unsigned build, then check packaged files. Optional simulator UDID runs Q8Tests.
set -euo pipefail
cd "$(dirname "$0")/../.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcodebuild -checkFirstLaunchStatus || {
    echo "请在 Xcode 中完成许可确认和初始化，再运行 iOS 验证。" >&2
    exit 69
}
dd="$HOME/Library/Developer/Xcode/DerivedData/BubbleTodo-Validation"
args=(-project BubbleTodo.xcodeproj -scheme BubbleTodo -derivedDataPath "$dd")
xcodebuild "${args[@]}" -configuration Release -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
app="$dd/Build/Products/Release-iphoneos/BubbleTodo.app"
test "$(plutil -extract CFBundleIdentifier raw -o - "$app/Info.plist")" = com.hygge.BubbleTodo
test -f "$app/Frameworks/llama.framework/llama"
test -f "$app/llama-LICENSE"
test -f "$app/MiniCPM-LICENSE"
test -f "$app/Metadata.appintents/extract.actionsdata"
if LC_ALL=C grep -Faqe ".q8lab" -e "-Q8LocalFixture" -e "-TestInMemoryTimeline" -e "127.0.0.1:18743" "$app/BubbleTodo"; then
    echo "检测到调试配置，请检查 Release 构建。" >&2
    exit 1
fi
if find "$app" -iname '*.gguf' -print | grep -q .; then
    echo "错误：权重不应进入应用包" >&2
    exit 1
fi
du -sh "$app"
if [[ $# -gt 0 ]]; then
    xcodebuild "${args[@]}" -configuration Debug -destination "platform=iOS Simulator,id=$1" -parallel-testing-enabled NO -only-testing:BubbleTodoTests test
fi
