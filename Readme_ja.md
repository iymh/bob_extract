# Windows 11 on Arm で IBM Bob IDE を使う

[English](README.md)

> **このスクリプトは、IBM が Bob IDE の Windows ARM64 ネイティブ版を提供するまでの非公式な回避策です。** IBM とは無関係のプロジェクトで、IBM の公式サポート対象外の使い方です。

IBM Bob IDE の公式 Windows x64 インストーラ（ユーザー版・システム版）を展開し、Windows 11 on Arm の x64 エミュレーションで起動します。

作成日: 2026-11-16 / 確認環境: Windows 11 ARM64（Apple silicon Mac 上の VMware Fusion）, IBM Bob 1.143.1+bob2.4.0（システム版）, 1.126.0+bob2.3.0（ユーザー版）

## インストールと更新

1. https://bob.ibm.com/ja/download から **Windows x64（ユーザー）** のインストーラをダウンロードする
   （`IBM-BobUserSetup-x64-<版>+bob<版>.exe`。デスクトップかダウンロードに置いたままでよい。
   システム版の `IBM-BobSetup-x64-<版>+bob<版>.exe` も使える。ファイル名は変えない）
2. このフォルダの **`Install-BobIDEOnArm.cmd` をダブルクリック**
3. 終わると Bob が起動する。以後はデスクトップ／スタートメニューの「IBM Bob」から起動

※ インストーラを直接実行しても「このプログラムはお使いのバージョンの Windows をサポートしていません。」で止まる（下記「背景」）。

### Install-BobIDEOnArm.ps1 のオプション

```powershell
.\Install-BobIDEOnArm.ps1                    # 最新インストーラで更新（同じ版ならスキップ）
.\Install-BobIDEOnArm.ps1 -Force             # 同じ版でも展開し直す
.\Install-BobIDEOnArm.ps1 -Launch            # 更新後に起動（Install-BobIDEOnArm.cmd はこれ付き）
.\Install-BobIDEOnArm.ps1 -Installer <path>  # インストーラを明示
.\Install-BobIDEOnArm.ps1 -InstallDir <dir>  # 配置先を変更（既定: このフォルダの app\）
.\Install-BobIDEOnArm.ps1 -NoShortcut        # ショートカットを作らない
```

`-InstallDir` のフォルダは丸ごと入れ替わる。指定できるのは、新規のフォルダ、空のフォルダ、配置済みの Bob のフォルダだけで、それ以外は何も変更せずに中止する。

スクリプトがやっていること:

1. スクリプトのフォルダ → デスクトップ → ダウンロードから `IBM-BobUserSetup-x64-*.exe` / `IBM-BobSetup-x64-*.exe` を探し、ファイル名の版が最新のものを選ぶ
2. `app\resources\app\product.json` の版と同じならスキップ
3. インストーラに IBM の有効なデジタル署名があるか確認（無ければ中止）
4. `tools\innounp\innounp.exe` で `staging\<版>\` に展開（innounp が無ければ固定した版を GitHub から取得し、SHA-256 を確認。別ドライブに配置するときは `<配置先>.staging\` に展開）
5. 展開結果に残る Inno Setup の定数名を本来のファイル名にリネーム（下表）
6. 起動中の Bob があれば終了確認 → `app\` を入れ替え（失敗したら元に戻す）
7. デスクトップ・スタートメニューにショートカット作成。ログは `update.log`

## フォルダ構成

| パス | 内容 |
|---|---|
| `Install-BobIDEOnArm.cmd` | ダブルクリック用ラッパー（実行ポリシーを一時的に回避して ps1 を呼ぶ） |
| `Install-BobIDEOnArm.ps1` | 展開・配置スクリプト本体 |
| `app\` | 配置済みの IBM Bob（`IBM Bob.exe`） |
| `tools\innounp\` | Inno Setup 展開ツール innounp |
| `staging\` | 展開作業用（成功すると消える） |
| `update.log` | スクリプトの実行ログ |

ユーザー設定・拡張機能は `%APPDATA%\IBM Bob` と `%USERPROFILE%\.bobide` にあり、`app\` を入れ替えても消えない。

## 背景（なぜこうなっているか）

- IBM Bob の Windows 版は **x64 のみ**で ARM64 版が無い（Mac は ARM/Intel 両方ある）。
- インストーラ（Inno Setup 6.4.1）が `ArchitecturesAllowed` で ARM64 を除外しているため、
  Windows on ARM では起動直後に「このプログラムはお使いのバージョンの Windows をサポートしていません。」で終了する。
  これは Inno Setup 組み込みのチェックなので `/VERYSILENT /SUPPRESSMSGBOXES` 等でも回避できない
  （`/LOG=...` を付けると `Windows architecture: Arm64` → EAbort の流れがログで確認できる）。
- ただし **アプリ本体は Windows 11 ARM の x64 エミュレーション（Prism）で普通に動く**。
  インストーラを通さず中身を取り出せばよい → Surface Pro 等の ARM 版 Windows でも同じ方法が使える見込み。
- VMware Fusion（Apple silicon）は仮想化でありエミュレーションではないため、CPU を x64 に偽装することはできない。
  x64 の Windows で確認したい場合は UTM（QEMU、非常に遅い）か、クラウドの x64 Windows VM を使う。

## 手作業でやる場合（スクリプトが壊れたとき用）

### 1. 展開

- **innoextract 1.9（2020年）は Inno Setup 6.4 に非対応**で `Stream error while parsing setup headers!` になる。使わない。
- **innounp 2.x**（https://github.com/jrathlev/InnoUnpacker-Windows-GUI のリリース `innounp-2.zip`）を使う。Inno Setup 7.1.1 まで対応。

```powershell
& .\tools\innounp\innounp.exe -x -y "-d$PWD\out" "$env:USERPROFILE\Desktop\IBM-BobUserSetup-x64-....exe"
```

### 2. リネーム

展開先 `out\{code_GetDestDir}\` が本体フォルダ。インストール時に決まる名前が定数のまま残るので直す
（名前は `resources\app\product.json` の値から決まる）。

| 展開直後の名前 | 正しい名前 | 由来 |
|---|---|---|
| `{code_GetExeBasename}`（拡張子なし・約226MB） | `IBM Bob.exe` | `nameShort` + `.exe` |
| `{code_GetVisualElementsManifest}` | `IBM Bob.VisualElementsManifest.xml` | `nameShort` |
| `bin\{code_GetBinDirApplicationCmdFilename}` | `bin\bobide.cmd` | `applicationName` |
| `bin\{code_GetBinDirApplicationFilename}` | `bin\bobide` | `applicationName` |
| `bin\{code_GetBinDirTunnelApplicationFilename}` | `bin\bobide-tunnel.exe` | `tunnelApplicationName` |

- exe 名は `Bob.exe` 等でも起動はするが、`bin\bobide.cmd` が `IBM Bob.exe` を前提にしているので正式名にする。
- `{app}\tools\inno_updater.exe` は自動更新用で不要。
- 管理者権限は不要（どちらの版のインストーラでも、中身をユーザーフォルダに置けば動く）。

### 3. 起動

`IBM Bob.exe` をダブルクリック。確認: `app\bin\bobide.cmd --version` → `1.143.1+bob2.4.0 / <commit> / x64`

## ハマりどころ

- **VS Code（Claude Code 等）のターミナルから起動すると即終了する**:
  環境変数 `ELECTRON_RUN_AS_NODE=1` が継承され、Bob が Node.js として動いて `bad option: --verbose` 等になる。
  `Remove-Item Env:ELECTRON_RUN_AS_NODE` してから起動する（スクリプトの `-Launch` は対処済み。ダブルクリックなら無関係）。
- `{` `}` を含むパスは PowerShell では `-LiteralPath` を使う。
- PowerShell 5.1 は BOM なし UTF-8 の日本語スクリプトを文字化けして読むので、`Install-BobIDEOnArm.ps1` は **UTF-8 BOM 付き**で保存する。
- PowerShell 5.1 では `param()` の既定値で `$PSScriptRoot` が空になる（スクリプト本文側で既定値を補っている）。
- 新しい版で未知の `{code_...}` 名が増えた場合、`update.log` に「未対応のプレースホルダー名」の警告が出る。
  `Install-BobIDEOnArm.ps1` の `$renames` に対応を追加する（`bin\*.cmd` や `.sh` の中身、`product.json` を見ると正しい名前がわかる）。

## 制約

- 自動更新なし（新版が出たら上の「インストールと更新」）
- ファイルの関連付け・PATH 登録（ターミナルからの `bobide` コマンド）・右クリックメニューなし
  （必要なら `app\bin` を PATH に追加すれば `bobide` は使える）
- IBM の公式サポート対象外の使い方
