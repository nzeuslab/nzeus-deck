"""Verify the packaged Windows entry points and board-specific payloads."""

import argparse
import collections
import hashlib
import zipfile


def contents(archive):
    return {name.split("/", 1)[1]: name for name in archive.namelist()
            if "/" in name and not name.endswith("/")}


def digest(archive, name):
    with archive.open(name) as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def verify(package, sources):
    with zipfile.ZipFile(package) as combined:
        files = contents(combined)
        assert len(files) == sum(not entry.is_dir() for entry in combined.infolist())
        assert not any(name.lower().endswith((".bat", ".cmd")) for name in files)
        names = collections.Counter(name.lower() for name in files)
        assert all(count == 1 for count in names.values()), names
        executables = [name for name in files if name.lower().endswith(".exe")]
        assert executables == ["NZEUS Deck Setup.exe"], executables
        assert combined.read(files[executables[0]])[:2] == b"MZ"
        assert "app/Setup.ps1" in files
        assert "app/CardActions.ps1" in files
        for board, source_path in sources.items():
            base = f"app/boards/{board}/more/installer/"
            if board == "HiChip":
                assert base + "NzeusCard.psm1" in files and base + "rescue-board.scr" in files
            else:
                assert base + "NzeusRk3326.psm1" in files
                wizard = combined.read(files[base + "gui-new-card.ps1"]).decode("utf-8-sig")
                assert "install.bat" not in wizard and "install-new-card.bat" not in wizard
            with zipfile.ZipFile(source_path) as source:
                expected = {name: old for name, old in contents(source).items()
                            if name.startswith("card/")}
                assert expected, board
                for name, old in expected.items():
                    new = files[f"app/boards/{board}/{name}"]
                    assert digest(combined, new) == digest(source, old), name
                print(f"{board}: {len(expected)} unchanged release files")
        print("One Windows app, zero batch files, and both board payloads verified.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("package")
    parser.add_argument("hichip")
    parser.add_argument("rockchip")
    args = parser.parse_args()
    verify(args.package, {"HiChip": args.hichip, "Rockchip": args.rockchip})
