"""Recreate ignored E5 runtime files without changing frozen evaluation reports."""

from __future__ import annotations

import json
import shutil
import sys
from pathlib import Path
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "src"))

from intent_support.data.bitext import sha256_file
from intent_support.experiments.g3_embedding import run


def _matches(entry: dict) -> bool:
    path = ROOT / entry.get("model_file", entry.get("file"))
    return path.exists() and sha256_file(path) == entry.get("model_sha256", entry.get("file_sha256"))


def main() -> None:
    frozen = json.loads((ROOT / "reports/g3/frozen_bundle.json").read_text())
    # The API only needs the classifier and the train bank. They are committed to Git, so a
    # fresh clone on any OS/CPU already has the exact bytes and nothing needs rebuilding.
    if all(_matches(frozen[key]) for key in ("classifier", "train_embedding")):
        print("Frozen E5 runtime files already match the bundle; nothing to restore")
        return
    print("Frozen E5 runtime files are missing or changed; rebuilding them from the frozen split")

    with TemporaryDirectory(prefix="nlp_asm_e5_restore_") as directory:
        scratch = Path(directory)
        for relative in ("reports/split_report.json", "data/processed/train.csv", "data/processed/validation.csv"):
            destination = scratch / relative
            destination.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(ROOT / relative, destination)
        recreated = run(scratch)
        for key in ("classifier", "train_embedding", "validation_embedding"):
            actual = recreated["selected" if key == "classifier" else key]
            expected = frozen[key]
            hash_key = "model_sha256" if key == "classifier" else "file_sha256"
            if actual[hash_key] != expected[hash_key]:
                raise ValueError(
                    f"Recreated {key} does not match the frozen SHA-256. Float32 output can differ by CPU/OS; "
                    "restore the committed files with `git checkout -- artifacts/g3` instead")
        for key in ("classifier", "train_embedding", "validation_embedding"):
            entry = frozen[key]
            relative = entry["model_file" if key == "classifier" else "file"]
            destination = ROOT / relative
            destination.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(scratch / relative, destination)
            if key != "classifier":
                shutil.copy2((scratch / relative).with_suffix(".json"), destination.with_suffix(".json"))
    print("Restored frozen E5 runtime files; final test and challenge reports were untouched")


if __name__ == "__main__":
    main()
