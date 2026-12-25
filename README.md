# IBM Bob IDE on Windows 11 on Arm

[日本語](Readme_ja.md)

> **This is an unofficial workaround until IBM releases a native Windows ARM64 version of Bob IDE.** This project is not affiliated with or endorsed by IBM, and IBM does not officially support running Bob IDE this way.

The scripts extract IBM's official Windows x64 installer (User or System) and set up Bob IDE to run under Windows 11's x64 emulation.

**Tested with** IBM Bob `1.143.1+bob2.4.0` (System) and `1.126.0+bob2.3.0` (User) on Windows 11 ARM64 in VMware Fusion on an Apple silicon Mac.

## Install or update

1. Download **Windows x64 (User)** for **Bob IDE** from the [IBM Bob releases page](https://bob.ibm.com/releases/?bob=ide). The System installer also works. Keep the original filename (`IBM-BobUserSetup-x64-*.exe` or `IBM-BobSetup-x64-*.exe`) and save it next to the scripts, on your Desktop, or in Downloads.
2. Double-click `Install-BobIDEOnArm.cmd`. The script checks that the installer has a valid IBM digital signature. If the `innounp` extractor is missing, the script downloads a fixed version from its [upstream GitHub releases](https://github.com/jrathlev/InnoUnpacker-Windows-GUI/releases) and verifies its SHA-256 hash.
3. Bob IDE opens when setup finishes. Use the **IBM Bob** shortcut on the Desktop or in the Start menu to open it later.

For updates, download the new installer and run the same CMD file again. Setup runs in your user account and works without administrator privileges.

### PowerShell options

Run `Install-BobIDEOnArm.ps1` directly from the project directory to choose an installer or change the setup behavior.

```powershell
.\Install-BobIDEOnArm.ps1
.\Install-BobIDEOnArm.ps1 -Installer 'C:\path\to\IBM-BobUserSetup-x64-1.126.0+bob2.3.0.exe'
.\Install-BobIDEOnArm.ps1 -InstallDir "$env:LOCALAPPDATA\BobIDE"
```

| Option | Behavior |
| --- | --- |
| `-Installer <path>` | Use the specified installer. By default, the script selects the highest version found next to the scripts, on the Desktop, or in Downloads. |
| `-InstallDir <path>` | Change the installation directory. The default is `app\` next to the scripts. Setup replaces the whole directory, so it must be new, empty, or an existing Bob IDE installation; anything else is refused. |
| `-Force` | Re-extract the installer when the same version is already installed. |
| `-Launch` | Open Bob IDE after setup or when the installed version matches. The CMD launcher includes this switch. |
| `-NoShortcut` | Skip creating Desktop and Start menu shortcuts. |

## Why this works

The tested x64 installer stops on Windows on Arm with “This program does not support the version of Windows your computer is running.” Its Inno Setup architecture check rejects ARM64 even though the extracted IDE can run under x64 emulation in the tested environment.

The script extracts the installer into `staging\` (or `<InstallDir>.staging\` when installing to another drive), restores the filenames that Inno Setup normally assigns, and moves the files into `app\`. It asks before stopping a running copy of Bob IDE and attempts to restore the previous installation if the move fails. Setup details are saved in `update.log`.

User settings and extensions are stored separately from the installation in `%APPDATA%\IBM Bob` and `%USERPROFILE%\.bobide`.

## Manual extraction

If the script fails on a new installer, download `innounp` 2.x from the [upstream releases](https://github.com/jrathlev/InnoUnpacker-Windows-GUI/releases), unpack it under `tools\innounp\`, and run the following with the path to your installer. The older `innoextract` 1.9 fails to parse the tested Inno Setup 6.4 installer.

```powershell
$installer = 'C:\path\to\IBM-BobUserSetup-x64-1.126.0+bob2.3.0.exe'
& .\tools\innounp\innounp.exe -x -y "-d$PWD\out" $installer
```

In `out\{code_GetDestDir}\`, rename the extracted placeholders using the values in `resources\app\product.json`. The names below match the tested versions.

| Extracted name | Rename to | Source field |
| --- | --- | --- |
| `{code_GetExeBasename}` | `IBM Bob.exe` | `nameShort` |
| `{code_GetVisualElementsManifest}` | `IBM Bob.VisualElementsManifest.xml` | `nameShort` |
| `bin\{code_GetBinDirApplicationCmdFilename}` | `bin\bobide.cmd` | `applicationName` |
| `bin\{code_GetBinDirApplicationFilename}` | `bin\bobide` | `applicationName` |
| `bin\{code_GetBinDirTunnelApplicationFilename}` | `bin\bobide-tunnel.exe` | `tunnelApplicationName` |

Double-click `IBM Bob.exe` to open the IDE. To verify the version, run `.\bin\bobide.cmd --version` from the folder containing `IBM Bob.exe`. For example, version 2.4.0 reports `1.143.1+bob2.4.0`, a commit ID, and `x64`.

## Troubleshooting and limitations

- If Bob IDE exits immediately from an Electron-based editor's terminal, run `Remove-Item Env:ELECTRON_RUN_AS_NODE` before launching it. The script's `-Launch` switch already clears this variable.
- Use `-LiteralPath` in PowerShell when working with the extracted placeholder filenames. If a newer installer leaves unknown `{code_...}` names, check `update.log` for the remaining names.
- Setup does not register file associations, context-menu entries, or the CLI on `PATH`. To use the CLI from any terminal, add the installation's `bin` directory to your user `PATH`.
