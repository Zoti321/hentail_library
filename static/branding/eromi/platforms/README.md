# Eromi 平台图标资源

本目录从已确认的 [v3 分层母稿](../eromi-master-editable.svg) 派生，保留圆章与「え」的比例、字形和品牌配色。五个平台的构建输入位于 `app/assets/icons/` 下的对应平台目录。更新资源时，请按下表同步构建输入，再按 [manifest.json](manifest.json) 中的 SHA-256 校验副本。

| 平台 | 从本目录复制 | 应用目标（相对 `app/`） |
| --- | --- | --- |
| Android | `android/res/` 下的目录 | `assets/icons/android/` |
| iOS、macOS | `<平台>/AppIcon.appiconset/*.png` | `assets/icons/<平台>/` |
| iOS、macOS | 同目录的 `Contents.json` | `<平台>/Runner/Assets.xcassets/AppIcon.appiconset/` |
| Windows | `windows/app_icon.ico` | `assets/icons/windows/` |
| Linux | `linux/hicolor/` | `assets/icons/linux/hicolor/` |

整体检查见 [平台预览图](platform-review.png)，源文件指纹与输出清单见 [manifest.json](manifest.json)，本机工具链的验证结果见 [native-validation.json](native-validation.json)。预览图中的系统遮罩与主题色是模拟效果，不是真机截图。

## Android

- `android/res/`：可以合并进 Android 模块的标准资源目录。
- `mipmap-mdpi / hdpi / xhdpi / xxhdpi / xxxhdpi`：48、72、96、144、192px 的旧版彩色图标与圆形图标。
- `mipmap-anydpi-v26`：API 26 起使用的自适应图标，包含独立前景与背景。
- `mipmap-anydpi-v33`：增加真正透明镂空的 `monochrome` 图层，支持主题图标。
- `drawable/eromi_launcher_foreground.xml` 与 `eromi_launcher_monochrome.xml`：108dp 原生 VectorDrawable。
- `android/play-store-icon-512.png`：512px 正方形商店图，未预制外层圆角或阴影。商店资源另行提交，不放入 `res/`。
- `android/foreground-108.svg`、`monochrome-108.svg`：适配后的可视化检查源，不作为 Android 运行时资源。

108dp 图层中，原始 1024 画布映射到中心 72dp 区域，每边留 18dp。圆章直径为 **54.5625dp**，完整位于中心直径 66dp 的安全圆内，径向余量约 5.72dp；字形与圆章一起缩放，没有单独放大或重画。系统最终显示尺寸和动画仍由 launcher 决定。

应用使用 `android:icon="@mipmap/ic_launcher"`，并通过 `android:roundIcon="@mipmap/ic_launcher_round"` 提供圆形入口。构建任务将完整资源集复制到 Android runner；不要把旧版 PNG 再叠在自适应前景中，否则会出现双重背景和过小的标志。

已使用 Android SDK Build Tools 36.0.0 的 `aapt2` 完成资源编译与链接，测试资源包使用 minSdk 21、targetSdk 36。该测试包只用于检查资源，不是应用安装包。

## iOS / iPadOS

`ios/AppIcon.appiconset/` 包含 `Contents.json` 与 19 个标准槽位所引用的 PNG，覆盖 iPhone、iPad、App Store。共用同一文件的槽位无需重复保存图片。

所有图像都是 sRGB、无 Alpha 通道、未裁切的正方形。1024px 商店图也不含烘焙圆角。使用 Xcode 的 AppIcon asset catalog 接入，保留项目自己的 bundle ID、签名及部署目标。

当前交付默认外观；没有另画未经确认的深色、透明或着色版本。系统对缺省外观的处理应在 Xcode 和目标系统上确认。

## macOS

- `macos/AppIcon.appiconset/`：16、32、128、256、512pt 的 1x / 2x 槽位，实际像素覆盖 16 至 1024px。
- `macos/Eromi.icns`：含 11 个普通与 Retina 条目的 ICNS 容器，便于需要直接引用 ICNS 的打包方式使用。

两者采用同一份未裁切方形画布。当前 Apple 指南要求将系统遮罩留给平台处理；旧版 macOS 对静态图标的呈现可能不同，因此 ICNS 不能替代实际 Dock 验收。

ICNS 已由独立的 Pillow 13.0.0 解码，所有条目的像素均与对应 PNG 一致。当前环境为 Windows，尚未执行 macOS 原生 ICNS 读取、`actool` 编译或 Dock 检查。

## Apple Icon Composer 分层素材

`apple/icon-composer/` 提供轮廓化的 `02-disc.svg`、`03-kana.svg` 与 [交接说明](apple/icon-composer/handoff-notes.json)。这些素材和标准 PNG 图标集可以分别使用。

在 macOS 的 Icon Composer 中：

1. 新建 iOS / macOS 的 1024 × 1024 画布，将背景色设为 `#38243F`。
2. 按圆章、字形的前后顺序导入 SVG，保留原始坐标；不要各自裁边或重新居中。
3. 保持已确认的实色造型，按默认、深色、透明、着色外观逐一预览，再决定系统材质参数。
4. 保存原生 `AppIcon.icon`，通过 Xcode 编译，并检查最低支持系统的回退外观。

**本目录没有伪造的 `.icon` 文件。** 分层素材已备齐，原生 Icon Composer 组装和验证尚需在 macOS 完成。标准 PNG asset catalog 仍是可用的独立交付方案。

## Windows

`windows/app_icon.ico` 包含 **16、20、24、32、40、48、64、128、256px** 九个尺寸。小尺寸采用带 Alpha 的 32bpp DIB，256px 条目采用 PNG 压缩；不是把 PNG 改成 ICO 后缀。

`windows/png/` 保留每个尺寸的源 PNG，`windows/eromi-desktop.svg` 保留桌面圆角底板版。该底板使用已确认预览中的圆角比例，圆角外透明。

已通过 Win32 `LoadImageW` 逐尺寸读取，九个尺寸的预乘 Alpha 像素均与源 PNG 一致。CMake 将应用目录的 ICO 同步到 runner 资源，Inno Setup 直接引用该构建输入。已在 Windows Release EXE 和安装器中逐一核对九帧的完整字节。窗口类通过 `IDI_APP_ICON` 加载图标，快捷方式指向同一 EXE。

## Linux

`linux/hicolor/` 提供 `scalable/apps/eromi.svg` 与 16、24、32、48、64、128、256、512px PNG 回退图。

Linux 构建将图标安装到 bundle 内的 hicolor 目录，GTK 窗口和 `.desktop` 入口使用 `eromi` 图标名。桌面 ID、二进制名与用户数据路径保持项目现有值。随 bundle 提供的 `install-desktop.sh` 可将桌面入口和图标注册到用户的 XDG 数据目录，并在升级时刷新由本脚本管理的入口。

## 重新生成

生成器位于 [tools/build-platform-icons.cjs](../tools/build-platform-icons.cjs)，仅使用 Node.js 与 sharp。它会先核对正式源文件校验值，再导出平台资源，并检查尺寸、sRGB、Apple 图标无 Alpha、目录引用、Android 安全区和图标容器结构。

从仓库根目录运行；如果没有可用的 sharp，可先安装到项目临时目录，不修改应用依赖：

```powershell
npm install --no-save --prefix .scratch/eromi-icon-tools sharp@0.35.5
$env:EROMI_SHARP_MODULE = (Resolve-Path '.scratch/eromi-icon-tools/node_modules/sharp').Path
node static/branding/eromi/tools/build-platform-icons.cjs
```

如果已经能直接 `require('sharp')`，可省略前两行。生成器不会替换应用文件或删除旧文件。修改母稿后，应先同步轮廓稿和独立图层并更新母稿检查记录，再重新导出；不能绕过源文件校验。

`native-validation.json` 记录本次实际执行的原生工具检查，不由纯图像生成器冒充重跑。资源变更后应重新运行相应工具检查并更新记录。

## 安装与升级验收

- Android 资源链接已通过。Gradle 下载依赖时 TLS 连接中断，完整 APK 构建、圆形与圆角遮罩、主题切换和旧版启动器显示待验收。
- Apple 使用默认 PNG 目录。需要在 macOS 上用 Xcode 编译，并检查 iPhone、iPad、Finder 和 Dock 在当前与最低支持系统上的外观。
- Windows 需检查安装后的快捷方式、任务栏、标题栏和文件管理器在 100%、150%、200% 缩放下的显示，以及 Debug/Profile 与 Release 的数据隔离。
- Linux 已通过独立 CMake 安装和模拟目录注册检查。解压后在最终目录运行 `./install-desktop.sh` 即可注册用户级入口。仍需在 Linux 桌面检查 GTK 窗口、启动器和 SVG 不可用时的 PNG 回退。
- 使用隔离测试环境安装旧版 Release，准备媒体库、目录、漫画进度和历史、偏好及备份，原地升级并重启。确认只有一个应用入口、图标刷新且原数据仍可访问。此次未执行系统安装或升级。
- 16px：顶部短笔细节余量较小，保留母稿已记录的限制；本轮没有重画字形。

## 官方依据

- [Android 自适应图标](https://developer.android.com/develop/ui/compose/system/icon_design_adaptive)：108dp 图层、安全区和单色层。
- [Google Play 图标规范](https://developer.android.com/distribute/google-play/resources/icon-design-specifications)：独立的 512px 商店资源。
- [Apple App icons](https://developer.apple.com/design/human-interface-guidelines/app-icons)：未裁切图层与图标格式。
- [Icon Composer 制作流程](https://developer.apple.com/documentation/xcode/creating-your-app-icon-using-icon-composer)：分层导入与原生文件。
- [Apple Asset Catalog 格式](https://developer.apple.com/library/archive/documentation/Xcode/Reference/xcode_ref-Asset_Catalog_Format/AppIconType.html)：PNG、尺寸和槽位定义。
- [Windows 图标构建](https://learn.microsoft.com/en-us/windows/apps/design/iconography/app-icon-construction)：多尺寸 ICO。
- [freedesktop Icon Theme Specification](https://specifications.freedesktop.org/icon-theme/latest/)：hicolor 目录和 SVG / PNG 回退。
