# TerraKit

原生的 SwiftUI **Terraria 存档编辑器**，用于解析、浏览和编辑人物存档（`.plr`）与世界存档（`.wld`）。零第三方依赖，支持 **iPhone**、**iPad** 与 **Mac Catalyst**。

- **当前版本**：`27.0.0 (2026123001)`
- **源代码许可证**：`GPL-3.0-only`（不含游戏素材，详见文末说明）

---

## 核心功能

### 存档库与安全机制
- 直接选择本地 Terraria 文件夹，自动扫描人物（`.plr`）与世界（`.wld`）存档并按修改时间排序
- 保存前自动备份原文件，内置备份浏览器支持查看与恢复历史备份
- 编辑过程内置撤销/重做与变更追踪

### 人物编辑（`.plr`）
- **人物外观**：实时角色立绘预览与外观参数编辑
- **物品与储物**：背包、装备、饰品栏及跨储物位复制/转移
- **状态与进度**：生命/魔力上限、增益效果（Buff）增删改、研究进度、升级项
- **预设与创建**：支持人物预设保存/套用，以及从现有存档创建或克隆人物

### 世界编辑（`.wld`）
- **地图图集（Atlas）**：世界地图光栅化渲染、多图层切换与图钉标记
- **勘探与工具**：地图勘探统计与测量工具
- **地形与记录**：地形编辑、宝箱索引与内容编辑、世界记录查看与坐标定位

### 物品图鉴与全局搜索
- 内置物品图鉴浏览器（含精灵图标、堆叠上限与前缀信息）
- 跨存档全局搜索物品，点击结果直接跳转到对应人物或世界宝箱位置

---

## 安装与使用

### 下载 Release（推荐）
前往本仓库的 **Releases** 页面下载对应平台的构建产物（首版：`27.0.0 (2026123001)`）。

### 存档目录位置
- **macOS（Mac Catalyst）**：在文件选择器中按 `⇧⌘G` 前往
  ```text
  ~/Library/Application Support/Terraria
  ```
- **iOS / iPadOS**：在「我的 iPhone」或「我的 iPad」中选择包含 `Players` 和 `Worlds` 的 Terraria 文件夹。

---

## 从源码构建

### 环境要求
- Xcode（支持 iOS 26.0 / macOS 26.0 SDK）
- Swift 5.0
- 目标平台：iOS 26.0+、iPadOS 26.0+、Mac Catalyst（macOS 26.0+）

### 步骤
1. 用 Xcode 打开 `TerraKit.xcodeproj`
2. 在 **Signing & Capabilities** 中将 `Team` 与 `Bundle Identifier`（当前为 `us.chongxi.TerraKit`）改为你自己的签名配置
3. 选择目标设备（iPhone / iPad / My Mac）并运行或 Archive 打包

### 项目结构
```text
TerraKit/
├── TerraKitApp.swift      # 应用入口
├── ContentView.swift      # 存档库主界面（自适应宽屏/窄屏）
├── SaveFiles.swift        # 存档读写、目录扫描与备份
├── BackupBrowser.swift    # 备份浏览器
├── LibrarySearch*.swift   # 全局跨存档搜索
├── Catalog/               # 物品图鉴、规则与素材数据
├── Player/                # .plr 编解码、外观、物品、进度、预设
└── World/                 # .wld 编解码、光栅化地图、勘探、地形与宝箱
Tests/
├── run.sh                 # 命令行测试入口
└── ...                    # Store / Player / World / Catalog / Library / Terrain / Atlas 测试
```

---

## 运行测试

项目测试通过 `swiftc` 直接编译运行，无需启动 Xcode 测试目标：

```bash
./Tests/run.sh
```

也可以传入本地真实的 `.plr` / `.wld` 存档文件做往返解析与校验测试：

```bash
./Tests/run.sh path/to/player.plr path/to/world.wld
```

---

## 许可证

本项目**原创源代码**采用 **GNU General Public License v3.0 only**（`GPL-3.0-only`，**不包含**“或任何更高版本”条款）发布，完整条款见 [LICENSE](LICENSE)。

```text
SPDX-License-Identifier: GPL-3.0-only
```

## 免责声明与素材版权说明

- **非官方工具**：TerraKit 为独立开源工具，与 **Re-Logic** 无任何关联，亦未获其官方认可或支持。
- **游戏素材除外**：`GPL-3.0-only` 许可证**仅适用于本仓库的原创源代码**，**不涵盖** `TerraKit/Catalog/` 目录中的 Terraria 游戏相关素材与数据文件（包括但不限于 `Terra-items.png`、`Terra-buffs.png`、`Terra-visual.png`、`TerraCatalog.json`、`TerraPrefixes.json`、`TerraSpecies.json`）。上述素材以及 Terraria 名称、商标、图标的版权均归 **Re-Logic** 所有。
- **数据安全**：虽然 TerraKit 在保存时会自动备份原文件，但修改存档仍有潜在风险，请在操作前自行保留额外备份，使用风险自负。
