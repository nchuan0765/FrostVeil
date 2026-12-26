# FrostVeil ❄️🌧️

**A tactile hardware-inspired macOS menu bar weather & ambient soundscape instrument.**  
**一款拟物实体硬件风格的 macOS 菜单栏桌面飘雪 / 落雨与白噪音混音小工具。**

![FrostVeil Preview](docs/hero_preview.png)

---

## ✨ 特性亮点 / Features

- **🎛️ 拟物实体硬件美学（浅瓷白 & 可可炭黑双色）**  
  灵感源自 Braun 工业设计与实体音响控制面板：实体雕塑推子、真实光追柔光灯槽、固定世界光照的三档旋钮、合成机械按键阻尼音效，以及关闭后暗成复古收音机的 `STANDBY · OFF` 待机电子屏。
- **❄️ 桌面物理下雪 & 静谧落雨（免敏感权限）**  
  支持全屏轻飘与底部边缘模式、前景悬浮或桌面壁纸层显示；支持**窗口顶部积雪、晃动窗口抖落积雪、鼠标划过带起微风**，完全不需要屏幕录制或辅助功能权限。
- **🎧 10 轨本地白噪音自由混音**  
  - **冬日微雪**：篝火 · 林风 · 冬日柔风 · 落雪 · 轻踏新雪  
  - **静谧雨景**：细雨 · 窗雨 · 叶雨 · 大雨 · 雷声  
  全本地内置，断网也能畅听，记忆你的专属混音配方。
- **🎄 11 个公历 / 农历节日菜单栏自动换装**  
  元旦、春节、元宵、情人节、清明、端午、七夕、中秋、国庆、万圣、圣诞到期自动为菜单栏与应用图标换上节日小配饰，节后零点自动摘下。
- **⚡ 纯原生轻量**  
  100% 原生 SwiftUI + AppKit + CoreAnimation + AVFoundation，支持 Apple Silicon (M1–M4) 与 Intel Mac（Universal 二进制），零广告、零追踪、不联网。

---

## 📥 安装使用 / Installation

- **系统要求**：macOS 13.0 (Ventura) 或更高版本（支持 Apple Silicon & Intel）
- 前往右侧 **[Releases](../../releases)** 页面下载最新的 `FrostVeil-Universal.dmg`，将 `FrostVeil.app` 拖入「应用程序」文件夹即可。

> **首次打开提示「已损坏 / 无法验证开发者」？**  
> 本项目为免费开源、未使用付费 Apple 开发者公证签名。遇到系统拦截时，任选以下一种方式即可正常打开：
> 1. 打开「系统设置 → 隐私与安全性」，拉到底部点击 **「仍要打开」**；
> 2. 或在终端执行一行命令清理下载隔离属性：
>    ```bash
>    xattr -cr /Applications/FrostVeil.app
>    ```

---

## 🛠️ 从源码编译 / Build from Source

需要 Xcode Command Line Tools（macOS 13.0+）：

```bash
git clone https://github.com/nchuan0765/FrostVeil.git
cd FrostVeil
./build.sh
```

编译完成后会在 `build/FrostVeil.app` 生成可直接运行的应用程序。

---

## 📄 开源协议与素材声明 / License & Credits

- 源代码采用 [MIT License](LICENSE) 开源。
- **音频素材说明**：上传公开仓库前，请确认 `Resources/Sounds/` 下 10 个自然白噪音音频的免版税 / CC0 来源并在此补充致谢。
