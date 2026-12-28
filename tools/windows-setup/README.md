# Windows setup for both boards

This test launcher wraps two separately built board releases. The setup program
asks for the board and rechecks the disk identity before acting on a selection.
Only use a spare card for a fresh install. A fresh install erases it.

Run these tests from the repository root in Windows PowerShell. They do not
access a physical card. The package test uses Python 3.11+ and the .NET Framework
C# compiler. It discards the test archive without opening the launcher.

```powershell
powershell.exe -NoProfile -STA -File tools/windows-setup/Setup.ps1 -SmokeTest
powershell.exe -NoProfile -File tools/windows-setup/verify-actions.ps1
python -B tools/windows-setup/test_package.py
```

For a release, use reviewed HiChip and RK3326 board ZIPs for the same revision.
Run the board-specific checks and privacy scans first. The verification step
compares the card files with their inputs and checks the packaged entry points.
It cannot establish that either board boots.

```powershell
python tools/windows-setup/build.py setup.zip hichip.zip rk3326.zip
python tools/windows-setup/verify.py setup.zip hichip.zip rk3326.zip
```
