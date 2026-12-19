"""Export the named XCTest attachments from an xcresult bundle."""
import argparse
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

LANGUAGES = ("en", "zh-Hans", "zh-Hant", "ja", "de", "nl")
SCREENS = ("01-device-playing", "02-wheel-library", "03-skin-flip")
EXPECTED = {f"store-{language}-{screen}" for language in LANGUAGES for screen in SCREENS}
FLOW_SCREENS = {
    "review-01-ready", "review-02-selected", "review-03-lit", "review-04-skin",
    "flow-library-search", "flow-settings", "flow-skin-code", "flow-share", "flow-queue", "flow-display",
}
SHOT_NAME = re.compile(r"^([a-zA-Z0-9-]+)(?=[_.]|$)")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("result", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--require-store", action="store_true")
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)

    exported = set()
    with tempfile.TemporaryDirectory(prefix="xcresult-", dir=args.output) as temp:
        raw = Path(temp) / "attachments"
        subprocess.run(["xcrun", "xcresulttool", "export", "attachments", "--path", str(args.result),
                        "--output-path", str(raw)], check=True)
        manifest = raw / "manifest.json"
        if manifest.is_file():
            for test in json.loads(manifest.read_text(encoding="utf-8")):
                for attachment in test["attachments"]:
                    match = SHOT_NAME.match(attachment.get("suggestedHumanReadableName", ""))
                    source = raw / attachment["exportedFileName"]
                    if (match and match[1] in EXPECTED | FLOW_SCREENS
                            and source.suffix.lower() == ".png" and source.is_file()):
                        shutil.copy2(source, args.output / (match[1] + ".png"))
                        exported.add(match[1])

    missing = EXPECTED - exported
    if args.require_store and missing:
        parser.exit(1, "Missing screenshot attachments: " + ", ".join(sorted(missing)) + "\n")
    print(f"Exported {len(exported)} named screenshots to {args.output}")


if __name__ == "__main__":
    main()
