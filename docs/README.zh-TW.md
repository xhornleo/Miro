<div align="center">

<img src="../assets/AppIcon_256.webp" width="112" height="112" alt="Miro 圖示" />

# Miro

**專為 macOS 打造的靜謐原生 Liquid Glass 翻譯工具。**

*語言如鏡，澄澈映現。*

<br />

[English](../README.md) · [简体中文](./README.zh-CN.md) · **繁體中文** · [日本語](./README.ja.md) · [한국어](./README.ko.md) · [Français](./README.fr.md) · [Deutsch](./README.de.md) · [Español](./README.es.md) · [Português](./README.pt.md) · [Русский](./README.ru.md) · [Italiano](./README.it.md) · [العربية](./README.ar.md)

</div>

<br />

<div align="center">
  <img src="../assets/showcase/hero-demo.webp" width="960" alt="Miro 懸停翻譯光球、多島式 Liquid Glass 浮動視窗、即時串流輸出與液態果凍操作塢" />
</div>

<br />

## 設計理念

多數翻譯工具總以生硬邊框、擁擠工具列與雜亂介面佔據畫面。**Miro** 褪去多餘干擾，只留下純粹意圖：懸停、輸入、閱讀，讓專注力始終延續。

以 Swift 與 SwiftUI 原生開發，專為 **macOS 26+** 而生。Miro 深度融入 Apple 的 **Liquid Glass** 材質語言，化作彼此獨立、折射光影的浮空玻璃島，輕盈懸浮於工作區之上。

---

## 核心亮點

### 多島式浮空 Liquid Glass
- **分離式玻璃架構**：分體式頂部軌道列、無邊框排印主卡片與浮空操作塢之間保留真實呼吸間距，讓桌布與底層文件自然透現。
- **雙態流體變形**：一鍵喚出 58pt 纖巧聚焦輸入膠囊；送出文字後，介面流暢延展為完整翻譯畫布，自動調整字級排版、可點擊 **UK / US 國際音標**與詞性標籤。
- **淺色與深色皆和諧**：針對淺色與深色模式細緻校準邊緣高光、對比度與通透質感，提供 **Regular** 與 **Clear** 兩種玻璃風格，並內建 `Glacier`、`Aurora`、`Amber`、`Pure` 四款稜鏡折射主題色。

### 液態果凍操作塢
- **拖曳融合微物理**：`複製`、`來源語言 | 目標語言` 與 `朗讀` 三枚懸浮玻璃膠囊，在譯文下方交織成富有彈性的液態操作塢。
- **雙語操控一氣呵成**：依據你的母語設定自動高亮外語側；拖曳中央語言膠囊向左滑動即可複製，向右滑動即可朗讀原文或譯文，伴隨自然融合吸附、翠綠確認光效與即時聲波律動。

<br />

<div align="center">
  <img src="../assets/showcase/features-showcase.webp" width="960" alt="Miro 淺色與深色 Liquid Glass、稜鏡主題、多引擎矩陣、自訂快捷鍵與 12 種語言" />
</div>

<br />

### 懸停即譯光學浮球
- **零點擊選字捕捉**：在瀏覽器、PDF 或編輯器中選取文字，Miro 精巧的雙透鏡光球便會於游標右上方悄然浮現；指標輕掠即刻啟動翻譯，全程不干擾剪貼簿。
- **輔助使用級判讀與三擊保護**：深度支援 WebKit 與 Chromium 文字選區檢測，保留雙擊選字與三擊選句手勢，並自動略過 Finder 點擊、按鈕、滑桿與非文字元件。

### 多引擎翻譯矩陣與離線音標
- **免設定即開即用**：內建免費翻譯引擎，以 Google 為主力並具備自動備援路由；支援長文並行語意分段、**0ms 即時 LRU 翻譯快取**、離線 **UK / US 雙國際音標**點按發音，以及辭典詞性標註。
- **自帶串流 AI 引擎**：自由串接 **DeepSeek**、**OpenRouter**、**Gemini**、**SiliconFlow**、本機 **Ollama** 或任何相容 OpenAI Chat Completions 介面的模型，享有逐字即時串流與內建連線測試。

### 12 語系智慧偵測與母語設定
- **混排辨識與母語感知**：自動偵測並互譯 **12 種語言**，涵蓋英語、簡體中文、繁體中文、日語、韓語、法語、德語、西班牙語、葡萄牙語、俄語、義大利語與阿拉伯語；結合**我的母語**設定自動決定翻譯方向、外語側音標與預設朗讀語系。
- **一鍵雙向切換**：自動避免來源與目標語言重複，點按即可瞬間對調翻譯方向。

### 自訂全域快捷鍵、原生自動更新與視窗動線
- **即時衝突偵測**：自由錄製全域快捷鍵，預設以 `⌥ Space` 喚出並自動聚焦浮動面板，以 `⌥ D` 翻譯選取文字；設定後立即生效並自動檢查按鍵衝突。
- **內建原生自動更新**：直連 GitHub Releases 檢查更新，經 **SHA-256 驗證**一鍵原子替換並重啟，更新後亦會自動核對輔助使用權限狀態。
- **智慧視窗動線與選單列良伴**：設定視窗於浮動面板前開啟並於關閉後自動還原；搭配雙透鏡 Retina 選單列圖示、一鍵暫停懸停光球、單一執行個體保護、原生登入啟動與 **8 種介面語言**。

---

<div align="center">
  <sub>專為 macOS 26+ 設計 · 以 Swift、SwiftUI 與原生 Liquid Glass 匠心打造 · <a href="https://github.com/xhornleo/Miro/releases/latest">最新版本下載</a></sub>
</div>
