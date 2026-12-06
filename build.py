#!/usr/bin/env python3
"""Build the installable plasmoid from the checked-in package tree."""
import json
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

root = Path(__file__).resolve().parent
package = root / "package"
metadata = json.loads((package / "metadata.json").read_text(encoding="utf-8"))
version = metadata["KPlugin"]["Version"]
output = root / "dist" / f"bring-here-{version}.plasmoid"
output.parent.mkdir(exist_ok=True)
with ZipFile(output, "w") as archive:
    for path in sorted(package.rglob("*")):
        if path.is_file():
            entry = ZipInfo(path.relative_to(package).as_posix())
            entry.create_system = 3
            entry.external_attr = 0o100644 << 16
            archive.writestr(entry, path.read_bytes(), compress_type=ZIP_DEFLATED)
print(output)
