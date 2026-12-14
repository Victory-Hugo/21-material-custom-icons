# 🎨 material-custom-icons

专为生物信息学和科研项目设计的 **Material Icon Theme**（pkief）自定义文件夹图标扩展。

支持 Positron、VS Code、Cursor、Windsurf、VSCodium、Trae 等编辑器。

本项目采用 Material Icon Theme 官方支持的外部 SVG 图标机制，**无需 Fork 官方扩展，也无需修改其任何源文件**。官方扩展可正常更新，自定义图标与原生图标无缝共存。

![preview](preview.png)

## 📂 支持的文件夹图标

文件夹名称不区分大小写。

| 图标 | 支持的文件夹名称 |
|---|---|
| 📊 表格（table） | excel, table, tables, spreadsheet, spreadsheets |
| 📝 手稿（manuscript） | manuscript, manuscripts |
| 📎 补充材料（supplementary） | supplementary |
| 📚 参考文献（reference） | reference, references |
| 🧬 FASTA | fa, fasta |
| 🧬 FASTQ | fq, fastq |
| 📦 BAM | bam |
| 🧬 VCF | vcf |
| 🌳 系统发育树（tree） | tree, trees |
| 🧬 基因（gene） | gene, genes |
| 📄 LaTeX（latex） | latex, tex |

## 📄 支持的文件图标

| 图标 | 支持的扩展名 |
|---|---|
| 🧬 FASTA | `.fa`, `.fasta` |
| 🧬 FASTQ | `.fq`, `.fastq` |
| 🧬 VCF | `.vcf` |
| 📦 BAM | `.bam` |
| 📦 SAM | `.sam` |
| 🌳 Newick | `.nwk`, `.newick` |

## 🚀 快速安装

无需提前下载或克隆本仓库。

安装前，请在编辑器的扩展市场中安装 **Material Icon Theme**，并将其设置为当前文件图标主题。

### 🪟 Windows（PowerShell）

打开 PowerShell，执行以下命令：

```powershell
irm https://raw.githubusercontent.com/Victory-Hugo/21-material-custom-icons/main/install.ps1 -OutFile $env:TEMP\mci.ps1; powershell -NoProfile -ExecutionPolicy Bypass -File $env:TEMP\mci.ps1
```

如果已经下载了本仓库的 ZIP 压缩包，解压后双击 `install.cmd` 即可安装。

### 🐧 WSL2 和 Linux

```bash
curl -fsSL https://raw.githubusercontent.com/Victory-Hugo/21-material-custom-icons/main/install.sh | bash
```

在 WSL2 环境中，安装脚本能够同时检测 Windows 端（`/mnt/c/Users/...`）和 Linux 端安装的编辑器。

脚本依赖 `python3` 和 `curl`（或 `wget`）。

### 🔄 重新加载编辑器

安装完成后，在编辑器中按下 `Ctrl+Shift+P`，执行：

**Developer: Reload Window（开发人员：重新加载窗口）**

## ⚙️ 安装脚本的工作原理

1. **自动检测 🔍**

   扫描已知的编辑器目录及所有 `~/.xxx/extensions` 目录，查找 `pkief.material-icon-theme-*` 扩展，并显示检测结果，包括扩展版本、图标路径和配置文件位置。

2. **选择与确认 ✅**

   如果检测到多个编辑器，可通过编号选择安装目标（例如 `1,3`，输入 `a` 表示全部选择）。确认前不会修改任何文件。

3. **获取图标 📥**

   优先使用本地仓库中的图标资源。如果脚本并非从本地仓库运行，则自动从 GitHub 下载指定分支或标签的压缩包，并支持失败重试。

4. **安装图标 📂**

   将 SVG 图标复制到 `<extensions>/material-custom-icons/` 目录，与官方扩展独立存放，避免官方扩展更新时覆盖自定义图标。

5. **合并配置 🛡️**

   仅修改 `material-icon-theme.folders.associations`（文件夹）和 `material-icon-theme.files.associations`（文件）两项的配置值，完整保留原有注释、格式、其他配置及用户已有的图标关联。

   修改前自动备份配置文件至 `settings.json.bak-<timestamp>`，写入后再次校验。如果校验失败，则自动恢复备份。如果原始 `settings.json` 存在语法错误，脚本将拒绝修改。

安装脚本支持安全地重复执行。如需更新图标，重新运行安装命令即可。

### 🛠️ 可选参数

| 功能 | Windows (`install.ps1`) | WSL 和 Linux (`install.sh`) |
|---|---|---|
| 跳过确认，为所有检测到的编辑器安装 | `-Yes` | `-y` |
| 使用本地图标资源 | `-Source <dir>` | `-s <dir>` |
| 指定分支或标签 | `-Ref v1.0` | `-r v1.0` |
| 指定非标准安装位置 | `-ExtensionsDir <dir> -SettingsPath <file>` | `-e <dir> -c <file>` |

在 Linux 中，可以通过以下方式向在线安装命令传递参数：

```bash
curl -fsSL https://raw.githubusercontent.com/Victory-Hugo/21-material-custom-icons/main/install.sh | bash -s -- -y
```

## 📐 图标路径规则（面向维护者）

Material Icon Theme 对文件夹图标和文件图标的路径拼接方式不同（见插件 `dist/extension/desktop/extension.cjs`）：

```text
文件夹：<extension>/dist/./../icons/folder-<value>.svg
文件：  <extension>/dist/./../icons/<value>.svg
```

**文件夹图标**：关联值中的第一个 `../` 会与前缀 `folder-` 拼接，形成目录名 `folder-..`，因此不会产生向上一级目录的效果。后续三个 `..` 分别向上跨越 `folder-..`、`icons` 和扩展目录，所以需要 **4 个** `../`。

**文件图标**：没有 `folder-` 前缀，两个 `..` 分别跨越 `icons` 和扩展目录，所以只需要 **2 个** `../`。

```text
文件夹：../../../../material-custom-icons/folder-xxx
文件：  ../../material-custom-icons/file-xxx
```

无需添加 `.svg` 后缀。文件夹会自动使用带 `-open` 后缀的展开状态图标；文件图标只需一个 SVG。

## 🧩 添加自定义图标或名称

1. 将图标放入 `icons/` 目录：
   - 文件夹：`folder-xxx.svg` 和 `folder-xxx-open.svg`，分别对应关闭和展开状态
   - 文件：`file-xxx.svg`

2. 在 `associations.json` 的对应分区中添加关联（名称统一使用小写即可）：

   ```json
   {
     "folders": { "folder-name": "folder-xxx" },
     "files":   { "*.ext": "file-xxx" }
   }
   ```

3. 提交并推送至 GitHub，然后在各设备上重新运行安装命令。安装脚本会检查所有引用的 SVG 是否存在。
