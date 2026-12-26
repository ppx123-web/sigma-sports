"""Pinned ONNX exports. Model installation is explicit, always before serving requests."""

from hashlib import sha256
import os
from pathlib import Path
import subprocess
from tempfile import NamedTemporaryFile

ROOT = Path(__file__).resolve().parent
MODELS = Path(os.getenv("RALLY_MODELS", ROOT / "models")).resolve()
REV = "a291e883f3d384f1f6ed4a63c683d9ea25a519b4"
WEIGHTS = {
    "tracknet3_fp32.onnx": "c0a4248e4626cb14c90375d8304d710caff0ef039590db9e3f515908fb19c513",
    "rtmo_s.onnx": "d0703d40d19f3921da51ae725402d5fdae4d2478c7442072d3101bd396f370d8",
}


def verified(path, digest):
    return path.is_file() and sha256(path.read_bytes()).hexdigest() == digest


def install():
    MODELS.mkdir(parents=True, exist_ok=True)
    for name, digest in WEIGHTS.items():
        target = MODELS / name
        if verified(target, digest):
            continue
        base = os.getenv("HF_ENDPOINT", "https://huggingface.co").rstrip("/")
        url = f"{base}/jinergenkai/badminton-analysis-web/resolve/{REV}/{name}"
        print("Downloading", name, flush=True)
        with NamedTemporaryFile(dir=MODELS, delete=False) as f:
            tmp = Path(f.name)
        try:
            subprocess.run(
                [
                    "curl",
                    "--fail",
                    "-sSL",
                    "--retry",
                    "3",
                    "--connect-timeout",
                    "15",
                    "--max-time",
                    "300",
                    "--proto",
                    "=https",
                    "-o",
                    str(tmp),
                    url,
                ],
                check=True,
            )
            if not verified(tmp, digest):
                raise RuntimeError(f"{name}: SHA-256 mismatch")
            tmp.replace(target)
        finally:
            tmp.unlink(missing_ok=True)


if __name__ == "__main__":
    install()
