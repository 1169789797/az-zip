param(
    [string]$DataDir = "",
    [string]$OutDir = "",
    [string]$Lz4Exe = "",
    [string]$SevenZipExe = "",
    [string]$Password = "",
    [switch]$ThreeStep,
    [switch]$Batch
)

$ProjectRoot = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrEmpty($DataDir)) { $DataDir = Join-Path $ProjectRoot "data" }
if ([string]::IsNullOrEmpty($OutDir)) { $OutDir = Join-Path $ProjectRoot "out" }
if ([string]::IsNullOrEmpty($Lz4Exe)) { $Lz4Exe = Join-Path $ProjectRoot "lz4_win64_v1_9_4\lz4.exe" }

$ErrorActionPreference = "Stop"

if ([string]::IsNullOrEmpty($Password)) {
    $Password = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String("5bCP5b+D6IKd"))
}

try {
    [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
} catch {}

$script:SevenZipPath = $null

function Resolve-SevenZip {
    param([string]$Hint)
    if ($Hint -and (Test-Path $Hint)) { return (Resolve-Path $Hint).Path }
    $local = Join-Path $ProjectRoot "7-Zip\7z.exe"
    if (Test-Path $local) { return (Resolve-Path $local).Path }
    return $null
}

function Write-Step {
    param([string]$Message)
    Write-Host ""
    Write-Host "==========================================" -ForegroundColor Cyan
    Write-Host "  $Message" -ForegroundColor Cyan
    Write-Host "==========================================" -ForegroundColor Cyan
}

function Invoke-7z {
    param([string[]]$ArgsList)
    $safeArgs = @()
    foreach ($a in $ArgsList) {
        if ($a -match '[\s&|<>^"]') {
            $safeArgs += '"' + ($a -replace '"', '\"') + '"'
        } else {
            $safeArgs += $a
        }
    }
    $cmdLine = 'chcp 936 >nul & "' + $script:SevenZipPath + '" ' + ($safeArgs -join ' ')
    Write-Host (">> 7z " + ($ArgsList -join ' ')) -ForegroundColor DarkGray
    & cmd /c $cmdLine
    if ($LASTEXITCODE -ne 0) {
        throw "7z failed with exit code: $LASTEXITCODE"
    }
}

function Write-PipelineDone {
    param(
        [string]$BaseName,
        [string]$FinalOutDir
    )
    Write-Host ""
    Write-Host "==========================================" -ForegroundColor Green
    Write-Host "  ALL DONE!" -ForegroundColor Green
    Write-Host "==========================================" -ForegroundColor Green
    Write-Host ""
    Write-Host "Base name: $BaseName"
    Write-Host "Final output: $FinalOutDir"
    Write-Host ""

    $outputItems = Get-ChildItem -Path $FinalOutDir -Recurse
    $folderCount = @($outputItems | Where-Object { $_.PSIsContainer }).Count
    $fileCount = @($outputItems | Where-Object { -not $_.PSIsContainer }).Count
    Write-Host ("Result stats: " + $folderCount + " folder(s), " + $fileCount + " file(s)")
}

function Invoke-Lz4 {
    param([string[]]$ArgsList)
    $safeArgs = @()
    foreach ($a in $ArgsList) {
        if ($a -match '[\s&|<>^"]') {
            $safeArgs += '"' + ($a -replace '"', '\"') + '"'
        } else {
            $safeArgs += $a
        }
    }
    $cmdLine = 'chcp 936 >nul & "' + $Lz4Exe + '" ' + ($safeArgs -join ' ')
    Write-Host (">> lz4 " + ($ArgsList -join ' ')) -ForegroundColor DarkGray
    & cmd /c $cmdLine
    if ($LASTEXITCODE -ne 0) {
        throw "lz4 failed with exit code: $LASTEXITCODE"
    }
}

function Get-Mp4PairKey {
    param([string]$Name)
    if ($Name -match '(?i)\.\.mp4$') {
        return (($Name -replace '(?i)\.\.mp4$', '').TrimEnd('.'))
    }
    return ([System.IO.Path]::GetFileNameWithoutExtension($Name)).TrimEnd('.')
}

function Test-Mp4PairRule {
    param($Files)
    $small = @($Files | Where-Object { $_.Name -match '(?i)\.\.mp4$' })
    $large = @($Files | Where-Object { $_.Name -notmatch '(?i)\.\.mp4$' })
    if ($small.Count -ne 1 -or $large.Count -ne 1) {
        return $false
    }
    return $true
}

function Get-BatchGroups {
    param([string]$Root)

    $groups = New-Object System.Collections.Generic.List[object]
    $skipped = New-Object System.Collections.Generic.List[string]

    foreach ($d in @(Get-ChildItem -Path $Root -Directory)) {
        $mp4 = @(Get-ChildItem -Path $d.FullName -Filter "*.mp4" -File)
        if ($mp4.Count -eq 2) {
            if (Test-Mp4PairRule -Files $mp4) {
                $groups.Add([PSCustomObject]@{
                    FolderName = $d.Name
                    DataPath   = $d.FullName
                    Mp4Files   = $null
                    Source     = "subfolder"
                })
            } else {
                $msg = "子文件夹 '$($d.Name)'：需要 1 个 xx.mp4 + 1 个 xx..mp4，实际: $($mp4.Name -join ', ')"
                Write-Warning $msg
                $skipped.Add($msg)
            }
        } elseif ($mp4.Count -gt 0) {
            $msg = "子文件夹 '$($d.Name)'：需要恰好 2 个 .mp4，实际 $($mp4.Count) 个"
            Write-Warning $msg
            $skipped.Add($msg)
        }
    }

    $rootMp4 = @(Get-ChildItem -Path $Root -Filter "*.mp4" -File)
    if ($rootMp4.Count -gt 0) {
        $byKey = @{}
        foreach ($f in $rootMp4) {
            $key = Get-Mp4PairKey -Name $f.Name
            if (-not $byKey.ContainsKey($key)) { $byKey[$key] = New-Object System.Collections.Generic.List[object] }
            $byKey[$key].Add($f) | Out-Null
        }

        $usedPaths = New-Object 'System.Collections.Generic.HashSet[string]'
        foreach ($key in ($byKey.Keys | Sort-Object)) {
            $files = @($byKey[$key] | Sort-Object Length -Descending)
            if ($files.Count -eq 2) {
                if (-not (Test-Mp4PairRule -Files $files)) {
                    $msg = "配对 '$key'：需要 1 个 xx.mp4 + 1 个 xx..mp4，实际: $($files.Name -join ', ')"
                    Write-Warning $msg
                    $skipped.Add($msg)
                    continue
                }
                foreach ($f in $files) { [void]$usedPaths.Add($f.FullName) }
                $groups.Add([PSCustomObject]@{
                    FolderName = $key
                    DataPath   = $Root
                    Mp4Files   = $files
                    Source     = "auto-pair"
                })
            } elseif ($files.Count -eq 1) {
                $msg = "未配对(仅 1 个): $($files[0].Name)（缺少同名的另一分卷）"
                Write-Warning $msg
                $skipped.Add($msg)
            } else {
                $msg = "配对 '$key'：需要恰好 2 个 .mp4，实际 $($files.Count) 个: $($files.Name -join ', ')"
                Write-Warning $msg
                $skipped.Add($msg)
            }
        }
    }

    return [PSCustomObject]@{
        Groups  = [object[]]$groups.ToArray()
        Skipped = [string[]]$skipped.ToArray()
    }
}

function Invoke-AzZipGroup {
    param(
        [string]$DataDir,
        [string]$WorkDir,
        [string]$OutDir,
        [switch]$ThreeStep,
        [string]$GroupLabel = "",
        [System.IO.FileInfo[]]$Mp4Files = $null
    )

    $labelPrefix = if ($GroupLabel) { "[$GroupLabel] " } else { "" }

    Write-Step ($labelPrefix + "Step 1: Copy mp4 -> ASCII 7z volumes (large->001, small->002)")

    if ($Mp4Files -and $Mp4Files.Count -eq 2) {
        $mp4Files = @($Mp4Files | Sort-Object Length -Descending)
    } else {
        $mp4Files = @(Get-ChildItem -Path $DataDir -Filter "*.mp4" -File | Sort-Object Length -Descending)
    }
    if ($mp4Files.Count -ne 2) {
        throw "Expected exactly 2 .mp4 files in data dir, found: $($mp4Files.Count)"
    }

    $baseName = $mp4Files[0].BaseName.TrimEnd('.')
    Write-Host "Original base name: $baseName"
    Write-Host ("Large (001): " + $mp4Files[0].Name + " (" + $mp4Files[0].Length + " bytes)")
    Write-Host ("Small (002): " + $mp4Files[1].Name + " (" + $mp4Files[1].Length + " bytes)")

    $safe7z001 = Join-Path $WorkDir "v.7z.001"
    $safe7z002 = Join-Path $WorkDir "v.7z.002"
    Copy-Item $mp4Files[0].FullName $safe7z001 -Force
    Copy-Item $mp4Files[1].FullName $safe7z002 -Force
    Write-Host "Copied as ASCII names: v.7z.001, v.7z.002"

    Write-Step ($labelPrefix + "Step 2: Extract 7z volumes -> inner payload (doc: .pdf; may be .mp4 etc.)")
    $step2Dir = Join-Path $WorkDir "s2"
    $null = New-Item -ItemType Directory -Path $step2Dir -Force

    Invoke-7z @("x", $safe7z001, "-o$step2Dir", "-p$Password", "-y")

    $step2Files = @(Get-ChildItem -Path $step2Dir -File)
    if ($step2Files.Count -eq 0) {
        throw "No file extracted in step 2 (check password and both v.7z.001 / v.7z.002)"
    }
    $pdfFile = $step2Files | Where-Object { $_.Extension -ieq '.pdf' } | Select-Object -First 1
    if (-not $pdfFile) {
        $pdfFile = $step2Files | Sort-Object Length -Descending | Select-Object -First 1
    }
    Write-Host ("Step 2 output: " + $pdfFile.Name + " (" + $pdfFile.Length + " bytes)")

    if ($ThreeStep) {
        Write-Step ($labelPrefix + "Step 3: inner payload -> ZIP -> extract image folders to out")
    } else {
        Write-Step ($labelPrefix + "Step 3: PDF -> ZIP -> extract video")
    }
    $step3Dir = Join-Path $WorkDir "s3"
    $null = New-Item -ItemType Directory -Path $step3Dir -Force

    $safeZip3 = Join-Path $step3Dir "a.zip"
    Copy-Item $pdfFile.FullName $safeZip3 -Force
    Write-Host "Copied inner payload -> ZIP: a.zip"

    Invoke-7z @("x", $safeZip3, "-o$step3Dir", "-p$Password", "-y")

    $finalOutDir = Join-Path $OutDir $baseName

    if ($ThreeStep) {
        $extracted = @(Get-ChildItem -Path $step3Dir | Where-Object { $_.Name -ne "a.zip" })
        if ($extracted.Count -eq 0) {
            throw "No folders/files extracted in step 3 (3-step pipeline). Expected image dir structure under s3."
        }
        if (Test-Path $finalOutDir) {
            Write-Host "Removing existing output dir: $finalOutDir"
            Remove-Item $finalOutDir -Recurse -Force
        }
        $null = New-Item -ItemType Directory -Path $finalOutDir -Force
        foreach ($item in $extracted) {
            $dest = Join-Path $finalOutDir $item.Name
            Move-Item -LiteralPath $item.FullName -Destination $dest -Force
            Write-Host ("Moved to out: " + $item.Name)
        }
        Write-PipelineDone -BaseName $baseName -FinalOutDir $finalOutDir
    } else {
        $videoFile = Get-ChildItem -Path $step3Dir -File | Where-Object { $_.Name -ne "a.zip" } | Select-Object -First 1
        if (-not $videoFile) {
            throw "No video file extracted in step 3 (5-step pipeline). If step 3 already has image folders, use run_step3.bat instead."
        }
        Write-Host ("Got video: " + $videoFile.Name + " (" + $videoFile.Length + " bytes)")

        Write-Step ($labelPrefix + "Step 4: Video -> LZ4 -> decompress")
        $step4Dir = Join-Path $WorkDir "s4"
        $null = New-Item -ItemType Directory -Path $step4Dir -Force

        $safeLz4 = Join-Path $step4Dir "b.lz4"
        Copy-Item $videoFile.FullName $safeLz4 -Force
        Write-Host "Copied video -> LZ4: b.lz4"

        Push-Location $step4Dir
        try {
            Invoke-Lz4 @("-d", $safeLz4)
        } finally {
            Pop-Location
        }

        $lz4Output = Get-ChildItem -Path $step4Dir -File | Where-Object { $_.Name -ne "b.lz4" } | Select-Object -First 1
        if (-not $lz4Output) {
            throw "No output file from LZ4 decompression"
        }
        Write-Host ("LZ4 output: " + $lz4Output.Name + " (" + $lz4Output.Length + " bytes)")

        Write-Step ($labelPrefix + "Step 5: LZ4 output -> ZIP -> extract to temp then move to out")
        $step5Dir = Join-Path $WorkDir "s5"
        $null = New-Item -ItemType Directory -Path $step5Dir -Force

        $safeZip5 = Join-Path $step5Dir "c.zip"
        Copy-Item $lz4Output.FullName $safeZip5 -Force
        Write-Host "Copied LZ4 output -> ZIP: c.zip"

        $extractTmp = Join-Path $WorkDir "result_tmp"
        if (Test-Path $extractTmp) { Remove-Item $extractTmp -Recurse -Force }
        $null = New-Item -ItemType Directory -Path $extractTmp -Force

        Invoke-7z @("x", $safeZip5, "-o$extractTmp", "-p$Password", "-y")

        if (Test-Path $finalOutDir) {
            Write-Host "Removing existing output dir: $finalOutDir"
            Remove-Item $finalOutDir -Recurse -Force
        }
        $null = New-Item -ItemType Directory -Path (Split-Path $finalOutDir -Parent) -Force
        Move-Item $extractTmp $finalOutDir -Force

        Write-PipelineDone -BaseName $baseName -FinalOutDir $finalOutDir
    }

    return [PSCustomObject]@{
        BaseName    = $baseName
        FinalOutDir = $finalOutDir
    }
}

Write-Step "Init: Check requirements"

if (-not (Test-Path $DataDir)) {
    throw "Data directory not found: $DataDir"
}
if (-not $ThreeStep -and -not (Test-Path $Lz4Exe)) {
    throw "lz4.exe not found: $Lz4Exe"
}

$pipelineName = if ($ThreeStep) { "3-step" } else { "5-step" }
$modeName = if ($Batch) { "batch" } else { "single" }
Write-Host ("Pipeline: $pipelineName | Mode: $modeName")

$resolved7z = Resolve-SevenZip -Hint $SevenZipExe
if (-not $resolved7z) {
    $expected = Join-Path $ProjectRoot "7-Zip\7z.exe"
    throw "7z.exe not found at: $expected. Place 7-Zip in the project folder or pass another path via -SevenZipExe."
}
$script:SevenZipPath = $resolved7z
Write-Host "7-Zip path: $resolved7z"

$null = New-Item -ItemType Directory -Path $OutDir -Force
Write-Host "Output dir: $OutDir"

if ($Batch) {
    $batchScan = Get-BatchGroups -Root $DataDir
    $batchGroups = @($batchScan.Groups)
    $skippedGroups = @($batchScan.Skipped)

    if ($batchGroups.Count -eq 0) {
        throw @"
No batch groups found under: $DataDir
规则：每组为 1 个大 xx.mp4 + 1 个小 xx..mp4（可按同名自动配对）
可将多组直接放在 data 根目录，或每组放入 data 子文件夹。
"@
    }

    $batchStamp = Get-Date -Format 'yyyyMMdd_HHmmss'
    $reportPath = Join-Path $OutDir ("batch_done_$batchStamp.txt")
    $okList = [System.Collections.Generic.List[string]]::new()
    $okSummary = [System.Collections.Generic.List[string]]::new()
    $failList = [System.Collections.Generic.List[string]]::new()
    $reportLines = [System.Collections.Generic.List[string]]::new()

    $reportLines.Add("批量解压报告 ($pipelineName)")
    $reportLines.Add("开始: " + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'))
    $reportLines.Add("数据目录: $DataDir")
    $reportLines.Add("输出目录: $OutDir")
    $reportLines.Add("待处理 " + $batchGroups.Count + " 组（data 平铺自动配对）")
    if ($skippedGroups.Count -gt 0) {
        $reportLines.Add("已跳过 " + $skippedGroups.Count + " 项（不符合规则）")
    }
    $reportLines.Add("")
    if ($skippedGroups.Count -gt 0) {
        $reportLines.Add("-------- 已跳过 --------")
        foreach ($s in $skippedGroups) { $reportLines.Add("  - $s") }
        $reportLines.Add("")
    }

    Write-Step "Batch: $($batchGroups.Count) group(s) to process"

    $idx = 0
    foreach ($g in $batchGroups) {
        $idx++
        Write-Host ""
        Write-Host ("========== Batch $idx / $($batchGroups.Count): $($g.FolderName) ==========") -ForegroundColor Yellow

        $workStamp = Get-Date -Format 'yyyyMMdd_HHmmss'
        $safeFolder = $g.FolderName -replace '[<>:"/\\|?*]', '_'
        $workName = "work_{0}_{1}" -f $workStamp, $safeFolder
        $WorkDir = (New-Item -ItemType Directory -Path (Join-Path $ProjectRoot $workName) -Force).FullName
        Write-Host "Work dir: $WorkDir"

        try {
            $invokeParams = @{
                DataDir     = $g.DataPath
                WorkDir     = $WorkDir
                OutDir      = $OutDir
                ThreeStep   = $ThreeStep
                GroupLabel  = $g.FolderName
            }
            if ($g.Mp4Files) { $invokeParams['Mp4Files'] = $g.Mp4Files }
            $result = Invoke-AzZipGroup @invokeParams
            Remove-Item $WorkDir -Recurse -Force
            Write-Host "Cleaned temp work dir: $WorkDir"
            $line = "[成功] 文件夹: $($g.FolderName) | 输出名: $($result.BaseName) | 路径: $($result.FinalOutDir)"
            $okList.Add($line)
            $okSummary.Add("$($g.FolderName) -> $($result.BaseName)")
            $reportLines.Add($line)
        } catch {
            $msg = $_.Exception.Message
            Write-Host ("[FAIL] $($g.FolderName): $msg") -ForegroundColor Red
            $line = "[失败] 文件夹: $($g.FolderName) | 原因: $msg | 临时目录保留: $WorkDir"
            $failList.Add($line)
            $reportLines.Add($line)
        }
    }

    $reportLines.Add("")
    $reportLines.Add("-------- 已完成 (" + $okList.Count + ") --------")
    if ($okSummary.Count -eq 0) {
        $reportLines.Add("(无)")
    } else {
        foreach ($s in $okSummary) { $reportLines.Add("  - " + $s) }
    }
    $reportLines.Add("")
    $reportLines.Add("-------- 失败 (" + $failList.Count + ") --------")
    if ($failList.Count -eq 0) {
        $reportLines.Add("(无)")
    } else {
        foreach ($line in $failList) { $reportLines.Add("  - " + $line) }
    }
    $reportLines.Add("")
    $reportLines.Add("结束: " + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'))

    $utf8Bom = New-Object System.Text.UTF8Encoding $true
    [System.IO.File]::WriteAllLines($reportPath, $reportLines, $utf8Bom)

    Write-Host ""
    Write-Host "Batch report: $reportPath" -ForegroundColor Green
    Write-Host ("Succeeded: $($okList.Count) | Failed: $($failList.Count)")

    if ($failList.Count -gt 0) {
        exit 1
    }
    exit 0
}

$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$WorkDir = (New-Item -ItemType Directory -Path (Join-Path $ProjectRoot "work_$stamp") -Force).FullName
Write-Host "Work dir: $WorkDir"

try {
    Invoke-AzZipGroup -DataDir $DataDir -WorkDir $WorkDir -OutDir $OutDir -ThreeStep:$ThreeStep | Out-Null
    Remove-Item $WorkDir -Recurse -Force
    Write-Host "Cleaned temp work dir: $WorkDir"
} catch {
  throw
}