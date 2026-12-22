"""Assemble a source release from an explicit, reviewed file list."""
from hashlib import sha256
from pathlib import Path
import argparse
import re
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parents[1]
NAME = "Waveform_Viewer_1.0.0"
PRIVATE = re.compile(rb"(?i)([a-z]:[/\\]users[/\\]|/[h]ome/|/[u]sers/|\.[c]odex_tmp|[\w.]+@[\w.]+\.[a-z]{2,})")
EXTENSIONS = {".html", ".md", ".m", ".py", ".txt", ".cff", ".json", ".csv", ".png", ".pdf"}


def checked(name):
    src = ROOT / name
    if not src.resolve().is_relative_to(ROOT) or src.resolve() != src or not src.is_file():
        raise ValueError(name)
    if (src.suffix not in EXTENSIONS and name not in {".gitignore", ".gitattributes"}) or src.relative_to(ROOT).as_posix() != name:
        raise ValueError(name)
    data = src.read_bytes()
    if PRIVATE.search(data):
        raise ValueError("Check for identifying content in " + name)
    return data


def stage(parent):
    out = parent.resolve() / NAME
    archive = out.parent / (NAME + ".zip")
    if out.exists() or archive.exists() or out.is_relative_to(ROOT):
        raise FileExistsError("Specify a fresh location outside the source tree.")
    names = (ROOT / "packaging/files.txt").read_text("utf8").splitlines()
    if sorted(set(names)) != names:
        raise ValueError("Use unique, sorted paths.")
    digests = {name: sha256(checked(name)).hexdigest() for name in names}
    out.mkdir(parents=True)
    manifest = "".join(f"{digest}  {name}\n" for name, digest in digests.items())
    with ZipFile(archive, "x") as z:
        for name in names + ["SHA256SUMS.txt"]:
            data = manifest.encode() if name == "SHA256SUMS.txt" else checked(name)
            if name in digests and sha256(data).hexdigest() != digests[name]:
                raise ValueError("Source changed during build")
            target = out / name
            target.parent.mkdir(parents=True, exist_ok=True)
            with target.open("xb") as f:
                f.write(data)
            info = ZipInfo(NAME + "/" + name, (2026, 1, 1, 0, 0, 0))
            z.writestr(info, data, ZIP_DEFLATED)
    with ZipFile(archive) as z:
        if z.testzip() is not None:
            raise ValueError("ZIP integrity failure")
    print(len(names), "reviewed paths")
    print(sha256(archive.read_bytes()).hexdigest(), archive.name)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination", type=Path)
    stage(parser.parse_args().destination)
