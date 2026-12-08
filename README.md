# STKP Electron Patch

Unofficial community compatibility patch for SimToolkitPro 1.3.6 on Windows x64. Not affiliated with SimToolkitPro, Navigraph or Jeppesen.

## Version 1.0.0 — known limitation

The patch engine and graphical installation and restoration have been tested by the project maintainer. Navigraph maps can occasionally remain on a loading spinner; restarting STKP has resolved this in observed tests. The underlying cause remains unknown.

## What it does

Updates Electron to 43.9.1 and better-sqlite3 to 12.12.0 (ABI 148), retains original icons, rebuilds the ASAR and adds a patch label. It disables the original application updater, enables TLS certificate verification and web security, and retains the original installation for restoration. It does not repair METAR services. User data is not intentionally modified or rolled back; back it up separately.

## Requirements

Windows x64, standard per-user STKP 1.3.6 installation, internet access, Windows PowerShell 5.1, curl.exe and tar.exe. No administrator rights expected for the standard installation. The GUI bundles .NET but uses Windows PowerShell internally with a process-scoped execution policy bypass. Unsigned executables may trigger SmartScreen.

## Usage

Close STKP after saving your work. Run the GUI and select Install patch or Restore original. Alternatively, in PowerShell:

```powershell
Unblock-File .\STKP-Electron-Patch.ps1
.\STKP-Electron-Patch.ps1
.\STKP-Electron-Patch.ps1 -Restore
```

Logs are written to the Windows temporary directory. The original installation is retained in `%LOCALAPPDATA%\Programs\simtoolkitpro.original`. Restoration retains the patched directory under a timestamped name. If a staging directory remains, inspect it before retrying.

## Build

Install the .NET 10 SDK on the build machine, then run `dotnet publish src/Installer.csproj -c Release -o publish`. The resulting Windows x64 EXE is in `publish`. Alternatively, run the included GitHub Actions workflow and download its artifact. No SDK is required on the end user's machine.

## Security and distribution

Downloads are checked against publisher-provided SHA256 values. npm audit is enforced for installer dependencies, not the entire original application. Transitive dependencies are not locked across installations. The original application has not undergone a security audit. No proprietary STKP files or third-party binaries are distributed in this source repository. Use only with a legitimately installed copy of STKP.
