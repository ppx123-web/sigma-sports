"""Reject private data and unexpected packages in the source tree and builds."""

import hashlib
import subprocess
import sys
import zipfile
from pathlib import Path, PurePosixPath

ROOT = Path(__file__).resolve().parents[1]
BLOCKED = (
    ".mp4", ".mov", ".m4v", ".webm", ".3gp", ".avi", ".mkv", ".m4a", ".mpg",
    ".jpeg", ".jpg", ".heic", ".fit", ".gpx", ".tcx", ".report.json",
    ".pem", ".key", ".jks", ".keystore", ".p12", ".pfx", ".der", ".cer",
    ".mobileprovision", ".provisionprofile", ".env", ".db", ".sqlite",
    ".sqlite3", ".log", ".tar", ".gz", ".dmg", ".zip", ".apk", ".aab",
)
PRIVATE_FILES = {
    "key.properties", "keystore.properties", "local.properties", "password",
    "credentials.json", "google-services.json", "googleservice-info.plist",
    ".netrc", "id_rsa", "id_ed25519",
}


def check_name(name):
    path = PurePosixPath(name.lower())
    if (path.is_absolute() or ".." in path.parts or path.name in PRIVATE_FILES
            or path.name.startswith(".env") or path.name.endswith(BLOCKED)):
        raise SystemExit(f"Unexpected private file or archive: {name}")


def check_source():
    tracked = subprocess.check_output(["git", "ls-files", "-z"], cwd=ROOT)
    paths = tracked.decode().strip("\0").split("\0")
    for name in paths:
        check_name(name)
        path = ROOT / name
        if (not name.startswith(("apps/flutter_app/", "apps/rally_android/",
                                 ".github/workflows/", "scripts/"))
                and name not in {".gitignore", "README.md", "LICENSE", "apps/badminton_server/models.py"}):
            raise SystemExit(f"Unexpected source path: {name}")
        if path.is_symlink() or path.stat().st_size > 1_000_000 or name.lower().endswith(".onnx"):
            raise SystemExit(f"Unexpected binary or link: {name}")
        data = path.read_bytes()
        if b"\x00" in data and not (name.endswith(".png") and
                                    ("/mipmap-" in name or "/AppIcon.appiconset/" in name)):
            raise SystemExit(f"Unexpected binary data: {name}")
    print(f"Checked {len(paths)} tracked files")


def check_package(path):
    sys.path.insert(0, str(ROOT / "apps" / "badminton_server"))
    from models import WEIGHTS

    with zipfile.ZipFile(path) as package:
        names = package.namelist()
        for name in names:
            check_name(name)
        license_path = ("assets/LICENSE" if path.suffix == ".apk"
                        else "Sigma Sports.app/Contents/Resources/LICENSE")
        if package.read(license_path) != (ROOT / "LICENSE").read_bytes():
            raise SystemExit("Packaged license does not match the repository")
        models = [n for n in names if n.lower().endswith(".onnx")]
        if path.suffix == ".apk":
            if sorted(models) != sorted("assets/" + name for name in WEIGHTS):
                raise SystemExit("Unexpected set of ONNX models")
            for name, digest in WEIGHTS.items():
                if hashlib.sha256(package.read("assets/" + name)).hexdigest() != digest:
                    raise SystemExit(f"Invalid model: {name}")
            for notice in ["MMPose", "TrackNetV3", "Models"]:
                package.getinfo(f"assets/licenses/{notice}.txt")
        else:
            if models or "Sigma Sports.app/Contents/MacOS/Sigma Sports" not in names:
                raise SystemExit("Unexpected macOS application layout")
        print(f"Checked {len(names)} archive entries in {path.name}")


if __name__ == "__main__":
    if len(sys.argv) == 1:
        check_source()
    for arg in sys.argv[1:]:
        check_package(Path(arg))
