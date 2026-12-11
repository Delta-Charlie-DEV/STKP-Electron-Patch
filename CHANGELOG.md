# Changelog

## 1.0.1
- Retry directory moves for up to 30 seconds when a directory is temporarily locked.
- Wait for staging processes to exit and dispose of the SQLite test process.
- Display retry countdown and guidance for closing Explorer and terminal windows.
- Restore the original installation automatically if the final move fails.
- Report recovered installation failures cleanly with exit code 1 and diagnostic logs.
- Validated temporary and persistent locks on Windows 11; successful community test on Windows 10 22H2.

## 1.0.0
- Unified public version number across the installer, patch label and logs.
- Improved DPI-aware interface, application icon and progress display.
- Added Exit after successful installation or restoration.
- Removed development-only labels.
- Installation and restoration tested with the preceding GUI build.

## 0.6.2 GUI preview
- Adds a Windows Forms wrapper and automated Windows build workflow.
- Embeds the validated 0.6.2 PowerShell engine; adapts confirmation prompts at runtime.
- Known intermittent Navigraph loading issue; GUI not yet tested.

## 0.6.2 engine
- Adds visible patch identification in the application.
- Retains fast ASAR rebuilding, publisher checksum checks, dependency audit, assisted closure and restoration.
