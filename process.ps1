param(
    [string]$DataDir = "$PSScriptRoot\data",
    [string]$OutDir = "$PSScriptRoot\out",
    [string]$Lz4Exe = "$PSScriptRoot\lz4_win64_v1_9_4\lz4.exe",
    [string]$SevenZipExe = "",
    [string]$Password = "",
    [switch]$ThreeStep
)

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
    $local = Join-Path $PSScriptRoot "7-Zip\7z.exe"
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

Write-Step "Init: Check requirements"

if (-not (Test-Path $DataDir)) {
    throw "Data directory not found: $DataDir"
}
if (-not $ThreeStep -and -not (Test-Path $Lz4Exe)) {
    throw "lz4.exe not found: $Lz4Exe"
}

if ($ThreeStep) {
    Write-Host "Pipeline: 3-step (mp4 volumes -> inner payload -> images to out)"
} else {
    Write-Host "Pipeline: 5-step (classic: ... -> video -> lz4 -> zip -> images)"
}

$resolved7z = Resolve-SevenZip -Hint $SevenZipExe
if (-not $resolved7z) {
    $expected = Join-Path $PSScriptRoot "7-Zip\7z.exe"
    throw "7z.exe not found at: $expected. Place 7-Zip in the project folder or pass another path via -SevenZipExe."
}
$script:SevenZipPath = $resolved7z
Write-Host "7-Zip path: $resolved7z"

$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$WorkDir = "$PSScriptRoot\work_$stamp"
$WorkDir = (New-Item -ItemType Directory -Path $WorkDir -Force).FullName
$null = New-Item -ItemType Directory -Path $OutDir -Force

Write-Host "Work dir: $WorkDir"
Write-Host "Output dir: $OutDir"

Write-Step "Step 1: Copy mp4 -> ASCII 7z volumes (large->001, small->002)"

$mp4Files = @(Get-ChildItem -Path $DataDir -Filter "*.mp4" | Sort-Object Length -Descending)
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

Write-Step "Step 2: Extract 7z volumes -> inner payload (doc: .pdf; may be .mp4 etc.)"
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
    Write-Step "Step 3: inner payload -> ZIP -> extract image folders to out"
} else {
    Write-Step "Step 3: PDF -> ZIP -> extract video"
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

    Write-Step "Step 4: Video -> LZ4 -> decompress"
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

    Write-Step "Step 5: LZ4 output -> ZIP -> extract to temp then move to out"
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

Remove-Item $WorkDir -Recurse -Force
Write-Host "Cleaned temp work dir: $WorkDir"
