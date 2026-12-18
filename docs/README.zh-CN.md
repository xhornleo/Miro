<div align="center">

<img src="../assets/AppIcon_256.webp" width="112" height="112" alt="Miro 图标" />

# Miro

**为 macOS 而生的静谧原生 Liquid Glass 翻译工具。**

*语言如镜，澄澈映现。*

<br />

[English](../README.md) · **简体中文** · [繁體中文](./README.zh-TW.md) · [日本語](./README.ja.md) · [한국어](./README.ko.md) · [Français](./README.fr.md) · [Deutsch](./README.de.md) · [Español](./README.es.md) · [Português](./README.pt.md) · [Русский](./README.ru.md) · [Italiano](./README.it.md) · [العربية](./README.ar.md)

</div>

<br />

<div align="center">
  <img src="../assets/showcase/hero-demo.webp" width="960" alt="Miro 悬停翻译光球、多岛式 Liquid Glass 浮窗、实时流式输出与液态果冻操作坞" />
</div>

<br />

## 设计理念

多数翻译工具总爱用生硬的边框、拥挤的工具栏和杂乱的界面占据屏幕。**Miro** 褪去多余装饰，只留下最纯粹的意图：悬停、输入、阅读，让思绪始终连贯。

基于 Swift 与 SwiftUI 原生构建，专为 **macOS 26+** 打造。Miro 深度契合 Apple 的 **Liquid Glass** 材质语言，以彼此独立、折射光影的浮空玻璃岛轻盈悬于工作区之上。

---

## 核心亮点

### 多岛式浮空 Liquid Glass
- **分离式玻璃架构**：分体式顶部轨道栏、无边框排印主卡片与浮空操作坞之间留出真实呼吸间距，让壁纸与底层文档自然透出。
- **双态流体变形**：轻按即可唤出 58pt 纤巧聚焦输入胶囊；提交文本后，界面顺滑舒展为完整翻译画布，并自动匹配字号排版与词性标签。
- **浅色与深色皆谐调**：针对浅色与深色模式精细调校边缘高光、对比度与通透质感，支持 **Regular** 与 **Clear** 双重玻璃风格，并提供 `Glacier`、`Aurora`、`Amber`、`Pure` 四款棱镜折射主题色。

### 液态果冻操作坞
- **拖拽融合微物理**：`复制`、`源语言 | 目标语言` 与 `朗读` 三枚悬浮玻璃胶囊，在译文下方组成富有弹性的液态操作坞。
- **双语操控一气呵成**：轻拖中央语言胶囊，向左滑即可复制，向右滑即可朗读源文或译文；胶囊间自然融合吸附，辅以翠绿确认光效与实时声波律动。

<br />

<div align="center">
  <img src="../assets/showcase/features-showcase.webp" width="960" alt="Miro 浅色与深色 Liquid Glass、棱镜主题、多引擎矩阵、自定义快捷键与 12 种语言" />
</div>

<br />

### 悬停即译光学浮球
- **零点击划词捕捉**：在浏览器、PDF 或编辑器中选中文字，Miro 精致的双透镜光球便会在光标旁悄然浮起；指针轻掠即刻触发翻译，全程不污染剪贴板。
- **辅助功能级精准识别**：通过智能界面检测分辨真实文本选区，自动忽略访达点击、按钮、滑块及非文本控件。

### 多引擎翻译矩阵
- **免配置即开即用**：内置免费翻译引擎，以 Google 为首选并具备自动降级路由；支持长文本并发语义分段、**0ms 即时 LRU 翻译缓存**，查词时自动附带词典词性标注。
- **自带流式 AI 引擎**：可自由接入 **DeepSeek**、**OpenRouter**、**Gemini**、**SiliconFlow**、本地 **Ollama** 或任意兼容 OpenAI Chat Completions 接口的模型，支持逐字流式输出与内置连通性测试。

### 12 语种智能识别与一键互译
- **混排文本精准辨识**：自动识别并互译 **12 种语言**，涵盖英语、简体中文、繁体中文、日语、韩语、法语、德语、西班牙语、葡萄牙语、俄语、意大利语与阿拉伯语，面对中英混排的技术文档同样从容准确。
- **一键双向切换**：自动避免源语言与目标语言重复，点按即可瞬间对调翻译方向。

### 自定义全局快捷键与顺滑窗口流
- **实时冲突检测**：支持自由录制全局快捷键，默认以 `⌥ Space` 唤出并自动聚焦浮窗，以 `⌥ D` 翻译当前选中文本；录制后即时生效，并自动检查按键冲突。
- **智能设置层级**：从浮窗打开偏好设置时，设置面板稳妥置于前端；关闭设置后，自动恢复之前的翻译浮窗。
- **静谧菜单栏常驻**：搭载专属双透镜视网膜图标，安静驻留于 macOS 菜单栏；支持一键暂停悬停光球、单实例防重、原生开机自启，并内置 **8 种界面语言**。

---

<div align="center">
  <sub>专为 macOS 26+ 设计 · 以 Swift、SwiftUI 与原生 Liquid Glass 匠心打造 · <a href="https://github.com/xhornleo/Miro/releases/latest">最新版本下载</a></sub>
</div>
