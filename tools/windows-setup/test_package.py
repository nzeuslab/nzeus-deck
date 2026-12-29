"""Build a disposable launcher with two tiny fixture ZIPs. Never run the EXE."""
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZipFile

from build import build
from verify import verify


def test_package():
    repo = Path(__file__).resolve().parents[2]
    with TemporaryDirectory(dir=Path(__file__).parent) as folder:
        work = Path(folder)
        hi = work / "hi.zip"
        rk = work / "rk.zip"
        bundle = work / "combined.zip"
        with ZipFile(hi, "w") as z:
            z.writestr("hi/card/test", b"HiChip fixture")
            z.writestr("hi/install.bat", b"")
            z.write(repo / "installer/NzeusCard.psm1", "hi/more/installer/NzeusCard.psm1")
            z.writestr("hi/more/installer/rescue-board.scr", b"fixture")
        with ZipFile(rk, "w") as z:
            z.writestr("rk/card/test", b"Rockchip fixture")
            z.writestr("rk/install-new-card.bat", b"")
            for name in ("NzeusRk3326.psm1", "gui-new-card.ps1"):
                z.write(repo / "ports/r36s-rk3326/installer" / name, "rk/more/installer/" + name)
        build(bundle, hi, rk)
        verify(bundle, {"HiChip": hi, "Rockchip": rk})


if __name__ == "__main__":
    test_package()
