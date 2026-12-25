<#
.SYNOPSIS
  IBM Bob の x64 インストーラ（User / System）を Windows on ARM 向けに展開・配置する。

.DESCRIPTION
  公式インストーラは ArchitecturesAllowed で ARM64 を除外しているため実行できない。
  このスクリプトは innounp でインストーラを展開し、Inno Setup の {code_...} 定数のまま
  残るファイル名を本来の名前に直して、固定の配置先へ入れ替える（x64 エミュレーションで動作）。

  - インストーラは次の順に探し、ファイル名のバージョンが最も新しいものを使う:
      スクリプトのフォルダ / デスクトップ / ダウンロード  （IBM-BobUserSetup-x64-*.exe / IBM-BobSetup-x64-*.exe）
  - 配置済みと同じバージョンなら何もしない（-Force で再展開）。
  - ユーザー設定・拡張機能は %APPDATA%\IBM Bob と %USERPROFILE%\.bobide にあり、
    配置先の入れ替えでは消えない。

.EXAMPLE
  .\Install-BobIDEOnArm.ps1                 # 最新のインストーラで更新
  .\Install-BobIDEOnArm.ps1 -Launch         # 更新後に起動
  .\Install-BobIDEOnArm.ps1 -Installer D:\IBM-BobUserSetup-x64-1.127.0+bob2.4.0.exe -Force
#>
[CmdletBinding()]
param(
    [string]$Installer,
    [string]$InstallDir,
    [switch]$Force,
    [switch]$Launch,
    [switch]$NoShortcut
)

$ErrorActionPreference = 'Stop'
$Root      = $PSScriptRoot
if (-not $InstallDir) { $InstallDir = Join-Path $Root 'app' }
$ToolsDir  = Join-Path $Root 'tools\innounp'
$Innounp   = Join-Path $ToolsDir 'innounp.exe'
$Staging   = Join-Path $Root 'staging'
$LogFile   = Join-Path $Root 'update.log'

# innounp は版とハッシュを固定して取得する（更新するときは両方を書き換える）
$InnounpUrl    = 'https://github.com/jrathlev/InnoUnpacker-Windows-GUI/releases/download/ui_2_2_14/innounp-2.zip'
$InnounpSha256 = '078DDB005AA17E669F0B5545980BFF92200F7401418174172DCA0D75F9E5D8F0'

function Write-Log([string]$msg) {
    $line = '{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $msg
    Write-Host $line
    Add-Content -LiteralPath $LogFile -Value $line -Encoding UTF8
}

# ファイル名 IBM-BobUserSetup-x64-1.126.0+bob2.3.0.exe からバージョンを取り出す
function Get-InstallerInfo([System.IO.FileInfo]$f) {
    if ($f.Name -match '-x64-(?<base>\d+(\.\d+)+)\+bob(?<bob>\d+(\.\d+)+)\.exe$') {
        [pscustomobject]@{
            File    = $f
            Version = '{0}+bob{1}' -f $Matches.base, $Matches.bob
            BobVer  = [version]$Matches.bob
            BaseVer = [version]$Matches.base
        }
    }
}

# 入れ替えで削除してよいフォルダか（存在しない / 空 / Bob の配置先）を確認する
function Assert-Replaceable([string]$path) {
    if (-not (Test-Path -LiteralPath $path)) { return }
    if (Test-Path -LiteralPath $path -PathType Container) {
        if (-not (Get-ChildItem -LiteralPath $path -Force | Select-Object -First 1)) { return }
        $json = Join-Path $path 'resources\app\product.json'
        if (Test-Path -LiteralPath $json) {
            $name = $null
            try { $name = (Get-Content -LiteralPath $json -Raw -Encoding UTF8 | ConvertFrom-Json).applicationName } catch { }
            if ($name -eq 'bobide') { return }
        }
    }
    throw "Bob の配置先ではない既存のファイルまたはフォルダのため、中止しました（変更していません）: $path"
}

# ---- 0. 配置先の確認 ----------------------------------------------------------
$InstallDir = [System.IO.Path]::GetFullPath($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($InstallDir))
$destRoot   = [System.IO.Path]::GetPathRoot($InstallDir)
if ($InstallDir.TrimEnd('\') -eq $destRoot.TrimEnd('\')) { throw "ドライブ直下は配置先にできません: $InstallDir" }
$InstallDir = $InstallDir.TrimEnd('\')
$backup     = "$InstallDir.old"
Assert-Replaceable $InstallDir
Assert-Replaceable $backup

# フォルダの移動はドライブをまたげないので、別ドライブなら配置先の隣で展開する
if ($destRoot -ne [System.IO.Path]::GetPathRoot($Root)) { $Staging = "$InstallDir.staging" }

# ---- 1. インストーラの決定 ----------------------------------------------------
if ($Installer) {
    $info = Get-InstallerInfo (Get-Item -LiteralPath $Installer)
    if (-not $info) { throw "ファイル名からバージョンを読み取れません: $Installer" }
} else {
    $searchDirs = @($Root, [Environment]::GetFolderPath('Desktop'), (Join-Path $env:USERPROFILE 'Downloads')) |
        Where-Object { Test-Path -LiteralPath $_ } | Select-Object -Unique
    $info = $searchDirs |
        ForEach-Object { Get-ChildItem -LiteralPath $_ -Filter 'IBM-Bob*Setup-x64-*.exe' -File } |
        ForEach-Object { Get-InstallerInfo $_ } |
        Where-Object { $_ } |
        Sort-Object BobVer, BaseVer -Descending |
        Select-Object -First 1
    if (-not $info) { throw "IBM-Bob(User)Setup-x64-*.exe が見つかりません（検索先: $($searchDirs -join ', ')）" }
}
Write-Log "インストーラ: $($info.File.FullName) (version $($info.Version))"

# ---- 2. 配置済みバージョンとの比較 --------------------------------------------
$installedProduct = Join-Path $InstallDir 'resources\app\product.json'
if ((Test-Path -LiteralPath $installedProduct) -and -not $Force) {
    $cur = (Get-Content -LiteralPath $installedProduct -Raw -Encoding UTF8 | ConvertFrom-Json).version
    if ($cur -eq $info.Version) {
        Write-Log "配置済みと同じバージョン ($cur) のためスキップ（再展開は -Force）"
        if ($Launch) { $env:ELECTRON_RUN_AS_NODE = $null; Start-Process -FilePath (Join-Path $InstallDir 'IBM Bob.exe') }
        return
    }
    Write-Log "配置済み: $cur → 更新: $($info.Version)"
}

# インストーラが IBM の有効な署名付きかを確認する（名前だけ同じ偽物を展開・起動しないため）
$sig    = Get-AuthenticodeSignature -LiteralPath $info.File.FullName
$signer = if ($sig.SignerCertificate) { $sig.SignerCertificate.SubjectName.Format($true) -split '\r?\n' } else { @() }
if ($sig.Status -ne 'Valid' -or $signer -notcontains 'O=International Business Machines Corporation') {
    throw "IBM の有効なデジタル署名を確認できないため中止しました（署名の状態: $($sig.Status)）: $($info.File.FullName)"
}

# ---- 3. innounp の用意（無ければ GitHub から取得し、ハッシュを確認） -----------
if (-not (Test-Path -LiteralPath $Innounp)) {
    Write-Log 'innounp が無いので取得します'
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    New-Item -ItemType Directory -Force $ToolsDir | Out-Null
    $zip = Join-Path $ToolsDir 'innounp-2.zip'
    Invoke-WebRequest $InnounpUrl -OutFile $zip -UseBasicParsing
    $hash = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash
    if ($hash -ne $InnounpSha256) {
        Remove-Item -LiteralPath $zip -Force
        throw "innounp の SHA-256 が一致しないため中止しました: $hash"
    }
    Expand-Archive -LiteralPath $zip -DestinationPath $ToolsDir -Force
    $found = Get-ChildItem -LiteralPath $ToolsDir -Recurse -Filter 'innounp.exe' | Select-Object -First 1
    if (-not $found) { throw 'innounp.exe が zip 内に見つかりません' }
    if ($found.FullName -ne $Innounp) { Copy-Item -LiteralPath $found.FullName $Innounp }
    Write-Log "innounp 取得: $InnounpUrl"
}

# ---- 4. 展開 ------------------------------------------------------------------
$work = Join-Path $Staging $info.Version
if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force }
New-Item -ItemType Directory -Force $work | Out-Null
Write-Log "展開中: $work"
& $Innounp -x -y -q "-d$work" $info.File.FullName | Out-Null
if ($LASTEXITCODE -ne 0) { throw "innounp が失敗しました (exit $LASTEXITCODE)" }

$appSrc = Join-Path $work '{code_GetDestDir}'
if (-not (Test-Path -LiteralPath $appSrc)) { throw "展開結果に {code_GetDestDir} がありません: $work" }

# ---- 5. {code_...} のファイル名を本来の名前へ ---------------------------------
$product = Get-Content -LiteralPath (Join-Path $appSrc 'resources\app\product.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$exeName = "$($product.nameShort).exe"   # bin\*.cmd がこの名前を前提にしている
$renames = [ordered]@{
    '{code_GetExeBasename}'                          = $exeName
    '{code_GetVisualElementsManifest}'               = "$($product.nameShort).VisualElementsManifest.xml"
    'bin\{code_GetBinDirApplicationCmdFilename}'     = "$($product.applicationName).cmd"
    'bin\{code_GetBinDirApplicationFilename}'        = "$($product.applicationName)"
    'bin\{code_GetBinDirTunnelApplicationFilename}'  = "$($product.tunnelApplicationName).exe"
}
foreach ($k in $renames.Keys) {
    $p = Join-Path $appSrc $k
    if (Test-Path -LiteralPath $p) {
        Rename-Item -LiteralPath $p -NewName $renames[$k]
        Write-Log "  rename $k -> $($renames[$k])"
    } else {
        Write-Log "  (見つからず) $k"
    }
}
$leftover = Get-ChildItem -LiteralPath $appSrc -Recurse | Where-Object { $_.Name -match '^\{code_' }
foreach ($l in $leftover) { Write-Log "  警告: 未対応のプレースホルダー名が残っています: $($l.FullName.Substring($appSrc.Length))" }
if (-not (Test-Path -LiteralPath (Join-Path $appSrc $exeName))) { throw "本体 $exeName がありません" }

# ---- 6. 起動中の Bob を確認して入れ替え ---------------------------------------
$running = Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Path.StartsWith("$InstallDir\",[StringComparison]::OrdinalIgnoreCase) }
if ($running) {
    $ans = Read-Host "IBM Bob が起動中です（$($running.Count) プロセス）。終了して更新しますか？ [y/N]"
    if ($ans -notmatch '^[yY]') { Write-Log '中止しました（展開結果は staging に残しています）'; return }
    $running | Stop-Process -Force
    Start-Sleep -Seconds 2
}

if (Test-Path -LiteralPath $backup) { Remove-Item -LiteralPath $backup -Recurse -Force }
if (Test-Path -LiteralPath $InstallDir) { Rename-Item -LiteralPath $InstallDir -NewName (Split-Path $backup -Leaf) }
try {
    Move-Item -LiteralPath $appSrc -Destination $InstallDir
} catch {
    Write-Log "配置に失敗したため元に戻します: $_"
    if (Test-Path -LiteralPath $backup) { Rename-Item -LiteralPath $backup -NewName (Split-Path $InstallDir -Leaf) }
    throw
}
if (Test-Path -LiteralPath $backup) { Remove-Item -LiteralPath $backup -Recurse -Force }
Remove-Item -LiteralPath $work -Recurse -Force
if (-not (Get-ChildItem -LiteralPath $Staging -Force | Select-Object -First 1)) { Remove-Item -LiteralPath $Staging -Force }
Write-Log "配置完了: $InstallDir\$exeName"

# ---- 7. ショートカット（デスクトップ・スタートメニュー） ----------------------
if (-not $NoShortcut) {
    $exePath = Join-Path $InstallDir $exeName
    $shell = New-Object -ComObject WScript.Shell
    foreach ($dir in @([Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Programs'))) {
        $lnk = $shell.CreateShortcut((Join-Path $dir "$($product.nameShort).lnk"))
        $lnk.TargetPath       = $exePath
        $lnk.WorkingDirectory = $InstallDir
        $lnk.IconLocation     = "$exePath,0"
        $lnk.Save()
    }
    Write-Log 'ショートカットを作成しました（デスクトップ・スタートメニュー）'
}

if ($Launch) {
    # VS Code 等の中から実行すると ELECTRON_RUN_AS_NODE=1 が継承され Node として起動してしまうので外す
    $env:ELECTRON_RUN_AS_NODE = $null
    Start-Process -FilePath (Join-Path $InstallDir $exeName)
}
