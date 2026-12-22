# ColorLab

macOS 原生配色工具：十六进制转换、色轮 / RGB 滑块、屏幕吸管、多色标渐变、CIE 1931 xy 色度图与色温白点。UI 参考 macOS 系统「颜色」面板，支持浅色 / 深色自适应。

## 下载

从 [Releases](../../releases) 下载最新版本的 `ColorLab-vX.Y.Z.zip`（如 `ColorLab-v1.0.0.zip`），解压后双击即可运行（macOS 13.0+，arm64）。

首次打开若被系统拦截，右键 →「打开」，或在「系统设置 → 隐私与安全性」中允许。应用为 ad-hoc 签名、无网络权限，所有计算在本地完成。

## 从源码构建

```bash
./build_app.sh          # 生成 build/ColorLab.app
open build/ColorLab.app
```

只需 Command Line Tools（`swiftc`），无需完整 Xcode。脚本会用 CoreGraphics 现场生成应用图标，编译 AppKit 界面与共享的色彩算法层，产出 arm64 原生应用。

## 两套界面

- **AppKit 版**（`AppKit/`，可运行版本）：无 SwiftUI 宏依赖，用系统 `swiftc` 即可编译打包成 `.app`。
- **SwiftUI 版**（`Sources/ColorLab/`，供 Xcode 编译）：`open ColorLab.xcodeproj`，选 `ColorLab` target，Command + R。部署目标 macOS 13.0+，Swift 5。

两版共用同一套色彩算法（`ColorConverter` / `ColorModel` / `ColorScience` / `GradientEngine`），通过 `COLORLAB_APPKIT` 条件编译开关隔离 UI 依赖。

## 文件结构

```
ColorLab/
├── build_app.sh                     一键打包脚本（含图标生成）
├── Info.plist                       app bundle 配置
├── ColorLab.xcodeproj/project.pbxproj  Xcode 工程（SwiftUI 版）
├── Assets/make_icon.swift           应用图标矢量生成脚本
├── AppKit/                          AppKit 界面层（可运行版本）
│   ├── AppKitMain.swift             窗口、主视图、交互
│   ├── Controls.swift               色轮/滑块/色度图/渐变/色板控件
│   └── Renderers.swift              位图渲染与屏幕吸管
├── Package.swift                    SwiftPM 清单
└── Sources/ColorLab/                SwiftUI 版源码
    ├── ColorLabApp.swift            @main 入口
    ├── ContentView.swift            主界面、工具栏、吸管、数值面板
    ├── ColorConverter.swift         Hex / RGB / HSV / HSL / XYZ / xy / Lab / OKLab / OKLCH
    ├── ColorModel.swift             统一颜色数据模型 + 收藏持久化
    ├── ColorHarmony.swift           配色方案：互补/分裂/类似/三分/四分/方形/单色
    ├── ColorScience.swift           光谱轨迹、色域三角形、Planckian locus、Duv
    ├── GradientEngine.swift         插值引擎、公式备注、CSS 导出
    ├── SupportingViews.swift        棋盘格、不透明度滑块、Hex 框、NSColorSampler
    ├── WheelView.swift              预渲染色轮位图 + 拖拽取色
    ├── RGBSlidersView.swift         RGB 渐变滑块
    ├── GamutDiagramView.swift       CIE 色度图与色温控制
    ├── GradientEditorView.swift     色标数量不限的渐变编辑器
    └── SwatchGridView.swift         收藏色板
```

## 功能

- **颜色输入**：Hex（3/4/6/8 位，含 Alpha），实时 RGB / HSB / Lab / OKLCH / xy 数值；非法输入高亮提示。
- **色轮 / RGB 滑块**：色轮外圈色相、半径饱和度、独立明度滑块；渐变各色标的位置会以带序号的小圆点标在色轮上；明度与不透明度滑块旁均有可编辑的百分比数值框（0–100%，支持直接输入）；RGB 三通道渐变滑块；点击渐变色标或拖动滑块，顶部 Hex、色轮、色度图圆点实时同步。
- **屏幕吸管**：`NSColorSampler` 从屏幕任意位置取色。
- **渐变**：默认 3 色标，可添加任意多个（自由配色下与色环节点数严格一致），每个色标上标有 1、2… 与色环节点对应；点击轨道空白处新增，拖拽改位置；角度与色标位置既可调滑块也可直接输入数值；线性 / 径向；五种插值 sRGB / Linear RGB / OKLab / OKLCH / HSL（下拉悬停有公式备注），其中 OKLCH 走极坐标短弧、保彩度，互补色（如红→青）过渡不发灰；CSS Color 4 导出（OKLCH 对应 `in oklch shorter hue`）。
- **色环（配色关系）**：以当前色为基准，环形色相盘标出和谐配色位置与序号。**预设方案下任意序号都可拖动**：拖动哪个节点，整套配色就一起旋转，让该节点停在指针处，同时保持方案内的角度关系（互补恒为 180°、三分恒为 120° 等）；已单独调过明度的节点随同旋转、明度不变。自由配色下拖动节点只改该节点。点按节点/色块只选中取色、不改动配色；右侧明度条默认调整整体，选中某个序号后只调整该节点明度，点序号①恢复整体。支持互补色、分裂互补、类似色、三分色、四分色、正方形、单色系 7 种预设方案。色环模式下渐变色标始终镜像当前配色，节点与色标都标 1、2…，颜色种类与数量完全一致。
  - **自由配色**：第 8 种方案，颜色完全由你挑选——「＋ 加入当前色」把当前色加入、拖动任意节点改其色相（保留饱和度/明度）、「清空」一键清除；色环上点按节点取色，下方色块点击应用、右键收藏；列表自动保存，重启保留。节点与渐变色标按序号一一对应（两边都标 1、2…），颜色种类与数量完全一致：拖动节点或增删颜色时渐变实时更新（数量不变时保留原有色标位置）；点选渐变色只作为当前色，不会被当成色环节点①。
  - 与「色轮」不同：色轮是取色器，色环展示的是配色理论中的色彩关系或自选组合。
- **CIE 1931 色度图**：马蹄形光谱轨迹 + 四种色域三角形（sRGB / P3 / Adobe RGB / Rec.2020）、黑色虚线黑体轨迹与 D65 白点、色温 2000–10000K 与 Duv 调节、明度滑块（改明度不改变色度坐标）、超色域警告、图内拖拽取点；渐变各色标以带序号小圆点标在色度图上，点击圆点取该色标颜色、拖动圆点可精确移动色标位置并实时改写该色标颜色（圆点用精确坐标绘制，跟手无偏移）；「放大」窗口支持滚轮缩放以鼠标为锚点、⌥ 拖拽平移。
- **收藏色板**：数量无上限，自动保存到 UserDefaults（重启保留）；点击取色；⌘ 点选 / ⇧ 连选多个色块，右键菜单批量删除、取消选择，或「清空全部」；拖拽色块可移动排序；色块超出可视区时滚动查看。
- **底部操作**：「复制 HEX」把当前颜色复制到剪贴板，「复制 CSS」把当前渐变 CSS 复制到剪贴板（回车快捷键），均有反馈提示。
- **窗口**：默认 720×920，左右边缘可自由拖动拉伸（最窄 640，高度固定），布局随宽度自适应并保留左右边距；渐变区的角度/位置滑块与 CSS 预览也随宽度伸展，CSS 最多三行换行完整显示，避免文字被截断。

## 核心公式

```text
sRGB -> Linear :  c <= 0.04045 ? c/12.92 : ((c+0.055)/1.055)^2.4

Linear RGB -> XYZ (D65):
  X = 0.4124564 R + 0.3575761 G + 0.1804375 B
  Y = 0.2126729 R + 0.7151522 G + 0.0721750 B
  Z = 0.0193339 R + 0.1191920 G + 0.9503041 B

XYZ -> xy      :  x = X/(X+Y+Z),  y = Y/(X+Y+Z)

OKLab          :  Linear RGB -> LMS -> cbrt -> L/a/b
Lab            :  XYZ / D65 -> f(t) -> L*/a*/b*

色温 -> 白点    :  Krystek 近似求 Planckian locus 上的 (x,y)，
                  再沿轨迹法线加 Duv 偏移（正值为绿，负值为品红）

渐变插值 (t = 色标间归一化位置, k 为通道)：
  sRGB       : C_k = A_k + (B_k - A_k)·t
  Linear RGB : C_k = sRGB⁻¹(A_k)·(1-t) + sRGB⁻¹(B_k)·t, 再编码回 sRGB
  OKLab      : (L,a,b) = (1-t)·OKLab(A) + t·OKLab(B), 再转回 sRGB
  OKLCH      : C,L 线性; h = h_A + Δh·t (Δh ∈ [-180°,180°], 最短弧), 再转回 sRGB
  HSL        : h = h_A + Δh·t (Δh ∈ [-180°,180°], 最短弧), s,l 线性
```

色域三角形顶点（xy）：

| 色彩空间 | R | G | B |
|---|---|---|---|
| sRGB | .6400, .3300 | .3000, .6000 | .1500, .0600 |
| Display P3 | .6800, .3200 | .2650, .6900 | .1500, .0600 |
| Adobe RGB | .6400, .3300 | .2100, .7100 | .1500, .0600 |
| Rec.2020 | .7080, .2920 | .1700, .7970 | .1310, .0460 |

## 已知边界

- Duv 偏移是在 CIE 1931 xy 平面内的可视化近似；严格的 Duv 定义在 CIE 1960 UCS 空间。
- xy -> RGB 使用 D65 逆矩阵并对负分量截断，未做色适应，主要用于色度图交互取点。
- 色轮与色度图的彩色底图预渲染为位图，仅明度 / 色温变化时重算，拖拽时不重算。
- 可运行版由 AppKit 实现；SwiftUI 版源码完整保留，但本机无 Xcode 宏插件未做整包编译，需在有 Xcode 的环境验证。
