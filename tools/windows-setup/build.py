"""Bundle the two Beta 6 releases under one Windows launcher."""

import argparse
import os
import pathlib
import shutil
import subprocess
import tempfile
import zipfile


HERE = pathlib.Path(__file__).resolve().parent
COMPILER = pathlib.Path(r"C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe")
FOLDER = "NZEUS Deck Setup"
LEGACY = {"install.ps1", "new-card.ps1", "uninstall.ps1",
          "add-games.ps1", "collect-logs.ps1"}
QUICK_START = """NZEUS Deck 1.0 Beta 6 | Windows Setup

Extract the entire ZIP. Open NZEUS Deck Setup.exe and accept the Windows
admin prompt. Choose the chip printed on your board, then choose the action.
Case color alone cannot identify the chip.

Update uses an existing NZEUS card. Fresh install erases the selected spare
card. Keep the original card and unplug other removable drives first.
Cancel any Windows format prompt. Wait for the installer to finish.

HiChip E3100 (HC16E3100V20, R36S V2.7)
Use an 8 GB or larger spare. You can read the original board file or use
the included recovery file for this board.

Rockchip RK3326 (R36S-V12, including XRetro Engine XRE3326W)
For a fresh install you need a working boot card for your console and a
separate 16 GB or larger spare. Follow the prompts to swap cards.

After safe eject, put the finished card in the OS/TF1 slot. Keep your
original card and a backup of your saves. This beta needs hardware testing.
"""


def add_board(output, board, source_path):
    with zipfile.ZipFile(source_path) as source:
        for entry in source.infolist():
            if entry.is_dir():
                continue
            _, _, relative = entry.filename.partition("/")
            if not relative or relative.lower().endswith((".bat", ".cmd", ".exe")):
                continue
            path = pathlib.PurePosixPath(relative)
            if path.is_absolute() or ".." in path.parts or "\\" in relative or ":" in relative:
                raise ValueError(f"Invalid path in release: {entry.filename}")
            if path.name == "READ ME FIRST.txt" or path.name in LEGACY:
                continue
            # Legacy install docs refer to the retired launchers.
            if relative == "more/INSTALL.md":
                continue
            destination = f"{FOLDER}/app/boards/{board}/{relative}"
            if relative == "more/installer/gui-new-card.ps1":
                # The shared app requires a graphical Windows session.
                wizard = source.read(entry).decode("utf-8-sig")
                wizard = wizard.replace(
                    '& (Join-Path $here "new-card.ps1"); exit',
                    "throw 'This installer needs a Windows desktop session.'",
                ).replace("install-new-card.bat", "Fresh install").replace("install.bat", "Update")
                output.writestr(destination, wizard.encode("utf-8-sig"))
                continue
            with source.open(entry) as old, output.open(destination, "w", force_zip64=True) as new:
                shutil.copyfileobj(old, new, length=1024 * 1024)


def build(out_file, hichip, rockchip):
    with tempfile.TemporaryDirectory(dir=HERE) as temp:
        work = pathlib.Path(temp)
        launcher = work / f"{FOLDER}.exe"
        compiler_environment = dict(os.environ, TMP=str(work), TEMP=str(work))
        subprocess.run(
            [str(COMPILER), "/nologo", "/target:winexe", "/platform:x64",
             f"/win32manifest:{HERE / 'launcher.manifest'}",
             f"/out:{launcher}", str(HERE / "Launcher.cs")],
            env=compiler_environment,
            check=True,
        )
        temporary_zip = work / "setup.zip"
        with zipfile.ZipFile(temporary_zip, "w", zipfile.ZIP_DEFLATED, compresslevel=3) as output:
            output.write(launcher, f"{FOLDER}/{launcher.name}")
            for filename in ("Setup.ps1", "CardActions.ps1"):
                output.write(HERE / filename, f"{FOLDER}/app/{filename}")
            output.writestr(f"{FOLDER}/START HERE.txt", QUICK_START)
            add_board(output, "HiChip", hichip)
            add_board(output, "Rockchip", rockchip)
        temporary_zip.replace(out_file)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=pathlib.Path)
    parser.add_argument("hichip", type=pathlib.Path)
    parser.add_argument("rockchip", type=pathlib.Path)
    args = parser.parse_args()
    build(args.output, args.hichip, args.rockchip)
