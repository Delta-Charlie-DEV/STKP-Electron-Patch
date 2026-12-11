# STKP Electron Patch

**Bring Navigraph maps back to SimToolkitPro 1.3.6.**

A free, unofficial community compatibility patch for Windows x64 that modernizes the Electron runtime used by SimToolkitPro without replacing the application itself.

[Download the latest release](https://github.com/Delta-Charlie-DEV/STKP-Electron-Patch/releases/latest) · [Report an issue](https://github.com/Delta-Charlie-DEV/STKP-Electron-Patch/issues)

## About SimToolkitPro

[SimToolkitPro (STKP)](https://simtoolkitpro.co.uk/) is a flight simulation companion application offering flight planning, flight tracking, a personal logbook, fleet management and integrated access to external services such as [Navigraph Charts](https://navigraph.com/).

STKP is particularly useful for bringing flight simulation tools together in one interface. This community project aims to keep an existing installation usable as modern web services evolve.

## Screenshot

![STKP Electron Patch v1.0.0 installer after successful installation](docs/images/installer.png)

*The graphical installer after successfully applying the patch (local username redacted).*

## Why was this patch created?

In SimToolkitPro 1.3.6, the embedded Navigraph Charts interface could still load flight plans, airport information and procedures, but the interactive map background no longer rendered correctly. The map could remain blank or display an endless loading spinner, even though Navigraph worked in a modern standalone browser.

Investigation identified a compatibility problem with STKP's original Electron 14.2.9 runtime, based on Chromium 93. The embedded browser lacks modern web APIs used by current mapping software. In particular, the Navigraph webview console reported a Mapbox GL error involving `AbortSignal.throwIfAborted()`, an API missing from that runtime.

Adding individual JavaScript polyfills was not sufficient to restore the map reliably. Instead of attempting to work around each missing browser feature, this project takes a different approach: modernizing the underlying browser runtime.

## How the patch solves the problem

The patch replaces Electron 14.2.9 with Electron 43.9.1, providing a much newer Chromium engine. It also replaces the native SQLite dependency with better-sqlite3 12.12.0, compatible with Electron's ABI 148, so that STKP can continue accessing its local databases.

The installer rebuilds the application archive (ASAR), applies targeted compatibility changes and preserves the original application icons. It keeps the original installation available for rollback and adds an `Electron Patch v1.0.1` label to the STKP interface.

| Component | Original STKP 1.3.6 | Patched installation |
| --- | --- | --- |
| Electron | 14.2.9 | 43.9.1 |
| Chromium | 93 | 150 |
| Native SQLite ABI | 97 | 148 |
| STKP application version | 1.3.6 | 1.3.6 |
| Navigraph map rendering | Observed compatibility failure | Restored in testing; occasional loading issue remains |

The original application is not rewritten. Existing shortcuts and the normal application workflow are retained. User data is not intentionally modified or rolled back; back it up separately.

## Features

- Graphical Windows installer with progress, elapsed time and detailed logs.
- One-click installation and restoration of the original application.
- Automatic detection of a standard STKP installation and assisted application closure.
- SHA256 verification of downloaded components and npm dependency audit.
- Original application icons and visible patch version identification.
- PowerShell source available as an alternative to the graphical installer.
- Automatic directory-move retries for up to 30 seconds, with a countdown and automatic rollback if installation fails.
- No administrator rights expected for a standard per-user installation.

## Installation

### Option 1 — Graphical installer (recommended)

1. Download the Windows executable from the [Releases page](https://github.com/Delta-Charlie-DEV/STKP-Electron-Patch/releases).
2. Save your work and close SimToolkitPro, along with File Explorer or terminal windows accessing its installation folders.
3. Run `STKP-Electron-Patch.exe` and select **Install patch**.
4. Wait for successful completion, then exit the installer and launch STKP using your usual shortcut.
5. Open Navigraph Charts and check that the map loads.

The executable is self-contained with respect to .NET. It uses Windows PowerShell internally, but you do not need to enter any commands. As the executable is unsigned, Windows SmartScreen may display a warning. Verify the download and its published SHA256 checksum before running it.

### Option 2 — PowerShell

Download `STKP-Electron-Patch.ps1`, open Windows PowerShell in its directory and run:

```powershell
Unblock-File .\STKP-Electron-Patch.ps1
.\STKP-Electron-Patch.ps1
```

## Requirements

- Windows x64 with Windows PowerShell 5.1, `curl.exe` and `tar.exe`.
- A legitimately installed copy of SimToolkitPro 1.3.6 in its standard per-user location.
- Internet access to download the required components.
- A valid Navigraph subscription where required by Navigraph services.

## Restoring the original installation

Close STKP and select **Restore original** in the graphical installer, or run:

```powershell
.\STKP-Electron-Patch.ps1 -Restore
```

The original application is retained in `%LOCALAPPDATA%\Programs\simtoolkitpro.original` while the patch is installed. Restoration retains the patched directory under a timestamped name. Logs are written to the Windows temporary directory. If a staging directory remains after a failed operation, inspect it before retrying.

Restoration rolls back the application files, not user data. Keep a separate backup of your data and settings.

## Automatic updates and future versions

### SimToolkitPro updates

The patch deliberately disables the original SimToolkitPro update-check and notification calls in the patched application. An official update could overwrite the modified Electron runtime or application archive and leave the installation in an inconsistent state. This is not a system-wide update block and does not prevent manual installation of an official release.

If a new official version of SimToolkitPro becomes available:

1. Back up your user data and settings, then close SimToolkitPro.
2. Run the patch installer and select **Restore original** (or use the PowerShell script with `-Restore`).
3. Install the official update using the official SimToolkitPro distribution or update mechanism.
4. Test Navigraph Charts in the updated application before considering any further patching. The official release may already resolve the compatibility problem.
5. Do not apply this patch to the new STKP version unless compatibility has been explicitly confirmed in the patch release notes.

Restoring the original application also restores its original updater code. The patch cannot guarantee that the official update service itself is operational.

### Community patch updates

The community patch does not have its own automatic update mechanism. Check the [GitHub Releases page](https://github.com/Delta-Charlie-DEV/STKP-Electron-Patch/releases) for new versions and compatibility information.

To upgrade the community patch, close STKP, back up your data, restore the original installation using the currently installed patch's installer, then download and verify the new patch release and follow its installation instructions. Do not install a new patch over an already patched application unless the new release explicitly supports that procedure.

## Startup behavior

STKP may display a temporary blank white screen during startup. The dashboard may take several tens of seconds to appear. Allow the application sufficient time to initialize before restarting it. It has not been established whether this behavior is related to the Electron upgrade.

## Known limitations

- Navigraph maps can occasionally remain on a loading spinner even after patching. Restarting STKP has resolved this in observed tests. The cause of this intermittent issue remains unknown.
- Compatibility with other STKP versions has not been established.

Installation and recovery from directory locks have been tested on Windows 11; a community tester confirmed successful installation and Navigraph rendering on Windows 10 22H2, but this is not a guarantee of compatibility with every system.

## Build from source

Install the .NET 10 SDK on the build machine and run:

```powershell
dotnet publish src/Installer.csproj -c Release -o publish
```

The Windows x64 executable is generated in `publish`. Alternatively, use the included GitHub Actions workflow to compile the installer and download its build artifact and SHA256 checksum. End users do not need the .NET SDK.

## Security and distribution

The installer checks downloaded components against publisher-provided SHA256 values and enforces npm audit for its installer dependencies. Transitive dependencies are not locked across installations. These checks do not constitute a security audit of the original application.

The patch enables TLS certificate verification and web security in the original application, but does not comprehensively harden its Electron architecture. The graphical installer uses a process-scoped PowerShell execution policy bypass to run its embedded script.

No proprietary STKP files or third-party binaries are distributed in this source repository. The patch operates on the user's existing installation and downloads required components during installation.

## Credits and disclaimer

This independent community project is intended to help users continue using SimToolkitPro with modern web services. Thanks to the SimToolkitPro developers for their original application and to the Electron and better-sqlite3 contributors for their work.

This project is not affiliated with, endorsed by or supported by SimToolkitPro, Navigraph or Jeppesen. All product names and trademarks belong to their respective owners. Use at your own risk and for flight simulation only, not for real-world navigation.
