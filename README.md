# az-zip

把伪装成 **mp4** 的 7z 分卷，按固定密码与改名链路解压到图片目录。支持 **单组 / 批量平铺**、**3 步短链路** 与 **5 步经典链路**。

提供两套运行方式：

| 版本 | 适合谁 | 配置方式 |
|------|--------|----------|
| **Go**（`bin/az-zip.exe`） | 日常双击、改输入输出路径、发给别人用 | 根目录 `config.txt` |
| **PowerShell**（`powershell/*.bat`） | 开发调试、命令行参数 | 双击对应 bat，或 `process.ps1` 参数 |

两套逻辑一致；批量时都会在 `out/` 下生成 `batch_done_时间戳.txt`。

---

## 前置条件

- **Windows**
- 项目根目录已有 **`7-Zip/7z.exe`**（便携版，勿删）
- **5 步链路** 还需要 **`lz4_win64_v1_9_4/lz4.exe`**
- 解压密码默认：**小心肝**（Go / PS 相同，可在 `config.txt` 或 `-Password` 修改）

---

## 目录结构（项目根）

```
az-zip/
├── README.md                 ← 本文
├── config.txt                ← Go 版配置（input/output 等）
├── build.bat                 ← 编译 Go → bin\az-zip.exe
├── run_go.bat                ← 运行 Go 版
├── bin/az-zip.exe            ← Go 可执行文件（需 build 或随包提供）
├── data/                     ← 默认输入（可在 config 改路径）
├── out/                      ← 默认输出 + 批量报告 txt
├── 7-Zip/                    ← 7z 工具
├── lz4_win64_v1_9_4/         ← 5 步专用
├── go/                       ← Go 源码
└── powershell/               ← PS 脚本与 bat 入口
    ├── process.ps1
    ├── run.bat / run_step3.bat
    ├── run_batch.bat / run_batch_step3.bat
    └── 解压改名串行脚本任务..md   （PS 版更细的说明）
```

运行后可能在项目根出现 **`work_*`** 临时目录：成功会自动删掉；某一组失败会**保留**该组目录便于排查。

---

## 输入文件怎么放

### 命名规则（每组 2 个文件）

- **大分卷（001）**：`名称.mp4`
- **小分卷（002）**：`名称..mp4`（**两个点**再跟 `mp4`）

同一「名称」为一对，例如：`紫灵.mp4` + `紫灵..mp4`。

### 单组

在输入目录里**只有这一对** mp4（默认即 `data/`）。

### 批量（推荐平铺）

**不用建子文件夹**，多组全部放进输入目录即可，例如：

```
data/
  紫灵.mp4
  紫灵..mp4
  副本.mp4
  副本..mp4
```

脚本按名称自动配对；缺一半、同名超过 2 个、命名不对的会**跳过**，并写在批量报告「已跳过」里。

仍支持 `data/某子文件夹/` 内各放一对（可选，与平铺可并存）。

---

## 选 3 步还是 5 步

| 链路 | 流程概要 | 何时用 |
|------|----------|--------|
| **3 步** | 分卷 → 内层 → **直接出图**到 `out/名称/` | 多数新包（如紫灵类） |
| **5 步** | 分卷 → 内层 → 视频 → lz4 → 再 zip 出图 | 老包、内层仍是「单文件视频」时 |

不确定时先试 **3 步**；Step 3 报「没有视频文件」时改用 **5 步** 或 `run.bat`。

---

## Go 版使用（推荐）

### 第一次 / 更新程序

1. 安装 [Go 1.21+](https://go.dev/dl/)（仅编译时需要）
2. 双击 **`build.bat`**，生成 `bin\az-zip.exe`
3. 编辑根目录 **`config.txt`**（路径相对 **config.txt 所在目录**，也可用绝对路径）

### 日常运行

- 双击 **`run_go.bat`**，或  
- 在**项目根**执行：`bin\az-zip.exe`  
- 指定配置：`bin\az-zip.exe -config D:\其它路径\config.txt`

> exe 放在 `bin\` 时，会自动把**上一级**当作项目根去找 `config.txt`。

### `config.txt` 配置项

| 键 | 含义 | 示例 |
|----|------|------|
| `input` | 输入目录 | `data` 或 `D:\in` |
| `output` | 输出目录 | `out` |
| `pipeline` | `3step` 或 `5step` | `3step` |
| `batch` | 批量平铺配对 | `true` / `false` |
| `password` | 解压密码（可省略，默认小心肝） | `password=xxx` |
| `seven_zip` | 7z 路径 | `7-Zip\7z.exe` |
| `lz4` | lz4 路径（5 步要） | `lz4_win64_v1_9_4\lz4.exe` |
| `work` | 临时 `work_*` 建在哪 | `.` 表示项目根 |

**单组示例**（输入里只有一对 mp4）：

```ini
input=data
output=out
pipeline=3step
batch=false
```

**批量平铺示例**（默认）：

```ini
input=data
output=out
pipeline=3step
batch=true
```

### 输出

- 每组结果：`out/<基础名>/`（内含解压出的文件夹/图片）
- 批量报告：`out/batch_done_yyyyMMdd_HHmmss.txt`（成功列表、失败、已跳过）

---

## PowerShell 版使用

所有 bat 在 **`powershell\`** 下，会**自动使用项目根**的 `data`、`7-Zip`、`out`（无需把数据放进 powershell 子目录）。

| 双击运行 | 链路 | 模式 |
|----------|------|------|
| `powershell\run_step3.bat` | 3 步 | 单组（`data` 内恰好 2 个 mp4） |
| `powershell\run_batch_step3.bat` | 3 步 | 批量平铺自动配对 |
| `powershell\run.bat` | 5 步 | 单组 |
| `powershell\run_batch.bat` | 5 步 | 批量 |

### 命令行（可选）

在项目根执行：

```powershell
powershell -ExecutionPolicy Bypass -File .\powershell\process.ps1 -ThreeStep
powershell -ExecutionPolicy Bypass -File .\powershell\process.ps1 -Batch -ThreeStep
powershell -ExecutionPolicy Bypass -File .\powershell\process.ps1 -DataDir D:\in -OutDir D:\out
```

常用参数：`-ThreeStep`、`-Batch`、`-DataDir`、`-OutDir`、`-Password`、`-SevenZipExe "路径"`。

指定 7z：先 `set 7Z_EXE=D:\path\7z.exe` 再运行 bat。

更细的步骤说明与排错见 **`powershell/解压改名串行脚本任务..md`**。

---

## Go 版 vs PowerShell 版

|  | Go | PowerShell |
|--|----|------------|
| 改输入/输出 | 改 `config.txt` | `-DataDir` / `-OutDir` 或改默认 `data`/`out` |
| 批量开关 | `batch=true/false` | 用 `run_batch*.bat` 或 `-Batch` |
| 分发 | 拷贝 exe + config + 7-Zip（+ lz4） | 需本机 PowerShell |
| 编译 | `build.bat` | 不需要 |

功能对齐：平铺配对、3/5 步、批量报告、成功删 `work_*`、失败保留。

---

## 常见问题

**批量提示找不到组**  
检查是否成对：`大.mp4` + `大..mp4`；`batch=true`（Go）或 `run_batch*.bat`（PS）。

**3 步报没有视频 / 5 步报 Step3 已有文件夹**  
包结构是短链路 → 用 3 步；是老链路 → 用 5 步。

**Go 找不到 config**  
`config.txt` 放在项目根；用 `run_go.bat` 或在项目根运行 exe。

**没有 `bin\az-zip.exe`**  
先运行 `build.bat`（需安装 Go）。

**中文路径乱码**  
Go / PS 已按 Windows 调用 7z；仍异常时用 `powershell` 版或把输入输出改到英文路径试一次。

---

## 开发者

```bat
build.bat
```

源码在 `go/`，模块名 `az-zip`，入口 `go/main.go`。

修改 PS 逻辑时编辑 `powershell/process.ps1`。

---

## 安全说明

仓库内配置与脚本含默认解压密码，仅用于本地解包；勿把含真实资源的 `data/`、`out/` 提交到公共仓库（已在 `.gitignore` 忽略 `data`、`out`、`work_*`）。