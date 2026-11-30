# Bản iOS (Swift + SpriteKit)

- `GameCore/`: logic thuần (Swift Package), kiểm thử bằng `swift test`.
- `App/`: app iOS SpriteKit + SwiftUI.
- `project.yml`: dự án Xcode tạo bằng XcodeGen.

Build trên máy Mac:

```sh
ios/scripts/prepare.sh          # giải nén ảnh, chép dữ liệu bản đồ
cd ios && xcodegen generate     # tạo TinySwordsAOE.xcodeproj
open TinySwordsAOE.xcodeproj
```

Trên GitHub, workflow `.github/workflows/ios.yml` tự build trên máy macOS, chạy kiểm thử, chụp ảnh iPhone giả lập và xuất file `.ipa` chưa ký (cài bằng SideStore).
