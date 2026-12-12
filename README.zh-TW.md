# 🎮 R-Shop（繁體中文版）

> **語言 / Language：** [English](README.md) | [繁體中文](README.zh-TW.md)

**在 Android 掌機與電視盒上，把你的復古遊戲庫打造成主機級 eShop 體驗的最快方式。**

R-Shop 是一款專為遊戲控制器優先設計的 Android 復古遊戲管理器。可連結本機資料夾、RomM 伺服器或網路芳鄰／FTP／Web 來源，透過貼近家機商店的介面瀏覽、搜尋並下載你的遊戲收藏。

<p align="center">
  <a href="https://averageconsumer.github.io/R-Shop/">
    <img src="screenshots/console_list.png" width="700" alt="R-Shop 主機總覽" />
  </a>
</p>

<p align="center">
  <a href="https://github.com/yangyws/R-Shop/releases">
    <img src="https://img.shields.io/badge/Download-Latest_APK-brightgreen?style=for-the-badge&logo=android&logoColor=white" alt="下載最新 APK" />
  </a>
  <a href="https://averageconsumer.github.io/R-Shop/">
    <img src="https://img.shields.io/badge/Website-Visit_R--Shop-blueviolet?style=for-the-badge&logo=google-chrome&logoColor=white" alt="官方網站" />
  </a>
  <a href="https://discord.gg/xVT26BHGqh">
    <img src="https://img.shields.io/badge/Discord-Join_Community-5865F2?style=for-the-badge&logo=discord&logoColor=white" alt="加入 Discord" />
  </a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/version-1.8.0--zh-blue?style=flat-square" alt="版本" />
  <img src="https://img.shields.io/badge/platform-Android-brightgreen?style=flat-square" alt="平台" />
  <img src="https://img.shields.io/badge/license-MIT-green?style=flat-square" alt="授權條款" />
</p>

---

## `main-zh` 分支重點強化

本分支同步自上游 `AverageConsumer/R-Shop`（`1.8.0`，已內建繁體中文介面與多端點備援網址），並額外加入以下實用修正與整合：

- **RomM Minerva BT 按需下載整合（搭配 [yangyws/romm-minerva-bt](https://github.com/yangyws/romm-minerva-bt)）**：當 RomM 遊戲尚未落地至 NAS 本機（`missing_from_fs: true`）時，卡片與版本清單會顯示藍色 `☁ BT` 徽章，首頁也會獨立統計「RomM 本地／雲端 BT／掌機本地」三種數量；點擊下載自動透過 `/api/minerva/download-rom/{id}` 觸發 NAS Aria2 BT 下載，支援於 App 內即時顯示進度、暫停／繼續／取消，完成後自動接續下載至掌機。
- **首頁網格卡片數量標籤溢位修正**：為卡片數量膠囊加上 `FittedBox(fit: BoxFit.scaleDown)`，避免縮小格線或遊戲數量達數萬款時文字超出邊框。
- **Flutter `3.50.1` 與 GitHub Actions 自動建置**：更新 Gradle `9.5.0` / AGP `9.3.1` / `intl` 相容性設定，每次推送至 `main-zh` 自動跑完測試、編譯 Release APK（`R-Shop-1.8.0-zh.apk`）並發佈至 [GitHub Releases](https://github.com/yangyws/R-Shop/releases)。

---

## 為什麼選擇 R-Shop？

大多數復古遊戲前端功能強大，但設定過程往往繁瑣得像在除錯。

R-Shop 專注於玩家真正重視的體驗：**快速進入遊戲**，並提供在掌機、手把與沙發電視上都順手的操作介面：

- **RomM QR Code 快速配對**：幾秒內完成伺服器與授權 Token 配對
- **自動對應來源與主機平台**：依常見資料夾命名規則自動配對
- **自動抓取遊戲簡介與封面截圖**：免登入額外帳號即可取得完整資訊
- **自動比對 RetroAchievements 成就**
- **僅在需要時才手動微調**，預設開箱即用

目標很單純：**掃描、連線、瀏覽、遊玩。**

---

## 核心特色

- **手把優先介面**：專為 Android 掌機與電視設計的十字鍵焦點導覽與 HUD 操作提示
- **統一來源管理**：整合 RomM、SMB、FTP、Web 與本機資料夾
- **備用網址自動切換**：支援為 RomM / Web 來源設定多組備用連線位址
- **全遊戲庫瀏覽**：支援「已安裝」、「我的最愛」、跨平台搜尋與網格縮放
- **背景下載佇列**：卡片與按鈕即時顯示下載、解壓縮與搬移進度
- **來源狀態標示**：每張遊戲卡片清楚呈現目前可取得的來源

---

## 畫面預覽

<p align="center">
  <img src="screenshots/console_list.png" width="400" alt="主機總覽" />
  <img src="screenshots/rom_list.png" width="400" alt="遊戲清單" />
</p>
<p align="center">
  <img src="screenshots/detail_screen.png" width="400" alt="遊戲詳情頁" />
  <img src="screenshots/download_queue.png" width="400" alt="下載佇列" />
</p>
<p align="center">
  <img src="screenshots/smb_setup.png" width="400" alt="來源設定" />
</p>

---

## 支援主機平台

R-Shop 支援 **69 種主機與掌機平台**，內建圖示、RetroAchievements 整合與資料夾自動對應：

- **Nintendo：** NES、SNES、N64、GameCube、Wii、Wii U、Switch、GB、GBC、GBA、NDS、3DS、DSi、Virtual Boy、FDS、Game & Watch
- **Sony：** PlayStation、PS2、PS3、PSP、PS Vita
- **Sega：** Master System、Mega Drive、Game Gear、Sega CD、32X、Saturn、Dreamcast、SG-1000
- **Atari：** 2600、5200、7800、Lynx、Jaguar、Jaguar CD、ST
- **NEC：** TurboGrafx-16、TurboGrafx-CD、PC-FX
- **Microsoft：** Xbox、Xbox 360
- **SNK：** Neo Geo MVS、Neo Geo Pocket、Neo Geo CD
- **其他：** WonderSwan、ColecoVision、Intellivision、Vectrex、MSX、Amstrad CPC、Commodore 64、Amiga、ZX Spectrum、Arcade、DOS 等

---

## 安裝方式

### 直接下載 APK
前往本儲存庫的 [Releases](https://github.com/yangyws/R-Shop/releases) 頁面下載最新的 `R-Shop-*-zh.apk` 安裝即可。

### 從原始碼建置（Flutter `3.50.1`）

```bash
flutter pub get
flutter test
flutter build apk --release
```

---

## 授權聲明

R-Shop **不提供、也不託管任何 ROM 檔案**。本軟體僅作為玩家管理與瀏覽自有伺服器、本機或合法取得遊戲庫的工具。

授權條款：[MIT](LICENSE)
