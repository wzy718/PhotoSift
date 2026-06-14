# PhotoSift Mac

PhotoSift Mac 是一个 Mac 本地优先的 AI 选片、分组和安全删废片工具。

第一版目标不是修图，而是帮用户把混乱照片快速整理成可判断、可保留、可安全删除的一组组照片。

## 当前工程内容

- 完整 PRD：`docs/PRD.md`
- macOS SwiftUI App 骨架
- 文件夹导入入口
- 本地扫描服务初版
- RAW/JPG/XMP 基础关系识别
- 项目首页、时间线、同一瞬间、A/B 擂台、删除篮、设置页

## 本地运行

```bash
xcodegen generate
xcodebuild -project PhotoSift.xcodeproj -scheme PhotoSift -configuration Debug -derivedDataPath DerivedData build
```

也可以生成工程后直接打开 `PhotoSift.xcodeproj`。

## 产品方向

核心原则：

- RAW 默认保护。
- AI 只给建议，不替用户决定。
- 删除前必须进入删除篮核对。
- 默认本地处理，不上传照片。

