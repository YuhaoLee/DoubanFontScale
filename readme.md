&lt;div align=&quot;center&quot;&gt;

&lt;h1&gt;DoubanFontScale&lt;/h1&gt;

&lt;p&gt;
  &lt;a href=&quot;https://github.com/YuhaoLee/DoubanFontScale/releases&quot;&gt;&lt;img src=&quot;https://img.shields.io/github/v/release/YuhaoLee/DoubanFontScale?label=Version&amp;color=blue&quot; alt=&quot;Version&quot;&gt;&lt;/a&gt;
  &lt;img src=&quot;https://img.shields.io/badge/Platform-iOS%2015.0%2B-lightgrey&quot; alt=&quot;Platform&quot;&gt;
  &lt;img src=&quot;https://img.shields.io/badge/Tech-Objective--C%20Runtime-orange&quot; alt=&quot;Objective-C&quot;&gt;
  &lt;a href=&quot;https://github.com/YuhaoLee/DoubanFontScale/actions/workflows/build.yml&quot;&gt;&lt;img src=&quot;https://img.shields.io/github/actions/workflow/status/YuhaoLee/DoubanFontScale/build.yml?label=Build&quot; alt=&quot;Build&quot;&gt;&lt;/a&gt;
&lt;/p&gt;

&lt;p&gt;轻量级 iOS 通用动态库插件（&lt;code&gt;.dylib&lt;/code&gt;），为未适配系统动态字体的豆瓣客户端（支持原版及 DoubanMApp 去广告版）提供全局字体大小缩放调节功能。&lt;/p&gt;

&lt;/div&gt;

## 功能特性

| 分类 | 说明 |
| :--- | :--- |
| **原生控件缩放** | 自动拦截 `UILabel` 与 `UITextView` 的字体及富文本（`NSAttributedString`）赋值，按比例全局放大字号 |
| **网页视图适配** | 自动向 `WKWebView` 注入文本缩放脚本，覆盖长评、日记等 H5 详情页面 |
| **防重复放大机制** | 通过关联对象标记已缩放的字体与富文本实例，避免列表滑动与 Cell 复用时字号越滚越大 |
| **全局手势开关** | 任意界面**双指长按 0.8 秒**呼出字号比例菜单（100% ~ 140%），选择后持久化保存 |
| **首次启动提示** | 首次安装或版本更新后启动时，底部弹出轻提示提醒手势呼出方式 |
| **零越狱依赖** | 纯原生 Objective-C Runtime 实现，无需 CydiaSubstrate / ElleKit，直接适配各类非越狱重签工具 |

## 下载与使用

前往 [Releases](https://www.google.com/search?q=https%3A%2F%2Fgithub.com%2FYuhaoLee%2FDoubanFontScale%2Freleases) 下载最新版本的 `DoubanFontScale.dylib`。

1. 使用 **LCsign**、**轻松签**、**全能签**、**Feather** 或 **Sideloadly** 等签名工具导入目标豆瓣 `.ipa`（如 `DoubanMApp`）。
2. 在注入插件选项中添加 `DoubanFontScale.dylib`，选择证书完成签名安装。
3. 安装后在 App 内**双指长按屏幕约 0.8 秒**，选择想要的字体比例（推荐 **110% ~ 120%**），重启 App 即可生效。

> 如需自行编译，Fork 本仓库后在 **Actions** 页面运行 `Build Dylib` 工作流（或推送 `v*` 标签触发自动发版）即可生成 `arm64` 动态库。

## 说明

- 由于豆瓣部分列表项或标签采用固定高度或单行截断设计，建议优先使用 **110% ~ 120%**；若比例过大（如 140%），个别按钮或标题边缘可能会出现 `...` 省略号。
- 本项目仅供个人学习与体验优化使用。
