#!/bin/bash
# Convert twrp.dependencies / omni.dependencies to local_manifest XML
# Based on azwhikaru/Action-TWRP-Builder scripts/convert.sh
# Usage: convert.sh <dependencies_file>

set -e

DEP_FILE="$1"

if [ -z "$DEP_FILE" ]; then
    echo "Usage: $0 <dependencies_file>"
    exit 1
fi

if [ ! -f "$DEP_FILE" ]; then
    echo "Dependencies file not found: $DEP_FILE"
    exit 1
fi

OUTPUT_DIR=".repo/local_manifests"
mkdir -p "$OUTPUT_DIR"

OUTPUT_FILE="$OUTPUT_DIR/roomservice.xml"

echo "<?xml version=\"1.0\" encoding=\"UTF-8\"?>" > "$OUTPUT_FILE"
echo "<manifest>" >> "$OUTPUT_FILE"

# Parse JSON-like dependency entries using python3
python3 - "$DEP_FILE" << 'PYEOF' >> "$OUTPUT_FILE"
import json
import sys

with open(sys.argv[1]) as f:
    deps = json.load(f)

for dep in deps:
    name = dep.get("repository", "")
    url = dep.get("repository", "")
    branch = dep.get("branch", "")
    target_path = dep.get("target_path", "")

    if not name:
        continue

    # Extract owner/repo from URL for remote fetching
    if "github.com" in url:
        parts = url.replace("https://github.com/", "").replace(".git", "").strip("/").split("/")
        if len(parts) >= 2:
            remote_name = parts[0]
            repo_name = "/".join(parts[:2])
        else:
            remote_name = "github"
            repo_name = url
    else:
        remote_name = "github"
        repo_name = name

    print(f'  <project name="{repo_name}" path="{target_path}" remote="github" revision="{branch}" />')

PYEOF

echo "</manifest>" >> "$OUTPUT_FILE"

echo "=== Generated roomservice.xml ==="
cat "$OUTPUT_FILE"
