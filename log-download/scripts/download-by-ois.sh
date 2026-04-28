#!/bin/bash
# Download and extract a log file using OIS (SIADA MCP) + Baidu BOS
# Flow: fileKey → SIADA MCP (tool YOUR_OIS_TOOL_ID) → STS credentials
#       → ois-download skill (generate_url.py) → presigned URL → download
# Usage: ./download-by-ois.sh <fileKey> [output_dir]
# Requires: curl, unzip, python3, jq, baidubce python package

FILE_KEY="${1:-}"
OUTPUT_DIR="${2:-/tmp/lisa_logs}"

GET_OIS_AUTH_SCRIPT="/workspace/skills/ois-download/scripts/get-ois-auth.sh"
GENERATE_URL_SCRIPT="/workspace/skills/ois-download/scripts/generate_url.py"

if [ -z "$FILE_KEY" ]; then
    echo "Usage: $0 <fileKey> [output_dir]"
    exit 1
fi

for cmd in curl jq python3; do
    if ! command -v "$cmd" &>/dev/null; then
        echo "Error: '$cmd' is required but not installed"
        exit 1
    fi
done

if [ ! -f "$GET_OIS_AUTH_SCRIPT" ] || [ ! -f "$GENERATE_URL_SCRIPT" ]; then
    echo "Error: ois-download skill not found. Make sure /workspace/skills/ois-download/ is installed."
    exit 1
fi

mkdir -p "$OUTPUT_DIR"

# Step 1: Get OIS STS credentials via getOisAuth MCP
echo "Downloading: $(basename "$FILE_KEY") ..."
STS_INFO=$(bash "$GET_OIS_AUTH_SCRIPT" "$FILE_KEY")
if [ $? -ne 0 ] || [ -z "$STS_INFO" ]; then
    echo "Error: Failed to get OIS STS credentials"
    exit 1
fi

# Step 2: Generate presigned URL using ois-download skill
# Decode bytes output from baidubce SDK (returns b'https://...' string)
DOWNLOAD_URL=$(python3 "$GENERATE_URL_SCRIPT" "$STS_INFO" | python3 -c "
import sys
url = sys.stdin.read().strip()
# Strip b'...' wrapper if present (baidubce returns bytes repr)
if url.startswith(\"b'\") and url.endswith(\"'\"):
    url = url[2:-1]
elif url.startswith('b\"') and url.endswith('\"'):
    url = url[2:-1]
print(url)
")

if [ -z "$DOWNLOAD_URL" ]; then
    echo "Error: Failed to generate presigned URL"
    exit 1
fi

# Step 3: Download
# Use a safe ASCII filename (strip non-ASCII chars for path safety)
FILENAME=$(basename "$FILE_KEY" | python3 -c "import sys,re; print(re.sub(r'[^\x00-\x7F]', '_', sys.stdin.read().strip()))")
DOWNLOAD_PATH="$OUTPUT_DIR/$FILENAME"
# Use Python to download — avoids shell quoting issues with long/special-char URLs
python3 - "$DOWNLOAD_URL" "$DOWNLOAD_PATH" << 'PYEOF'
import sys, urllib.request, shutil
url, dest = sys.argv[1], sys.argv[2]
with urllib.request.urlopen(url) as r, open(dest, 'wb') as f:
    shutil.copyfileobj(r, f)
PYEOF
DOWNLOAD_SIZE=$(du -sh "$DOWNLOAD_PATH" | cut -f1)

# Step 4: Detect file type and extract
EXTRACT_DIR="$OUTPUT_DIR/extracted_$(basename "$FILE_KEY")"
mkdir -p "$EXTRACT_DIR"

MAGIC=$(python3 -c "
with open('$DOWNLOAD_PATH', 'rb') as f:
    b = f.read(2)
if b == b'\\x1f\\x8b': print('gzip')
elif b == b'PK': print('zip')
else: print('unknown')
")

echo "Extracting ($MAGIC)..."
if [ "$MAGIC" = "gzip" ]; then
    INNER_ZIP="$DOWNLOAD_PATH.zip"
    gunzip -c "$DOWNLOAD_PATH" > "$INNER_ZIP"
    unzip -q "$INNER_ZIP" -d "$EXTRACT_DIR/"
    rm "$INNER_ZIP"
elif [ "$MAGIC" = "zip" ]; then
    unzip -q -o "$DOWNLOAD_PATH" -d "$EXTRACT_DIR/"
else
    echo "Warning: unknown file format, skipping extraction. Raw file: $DOWNLOAD_PATH"
    exit 0
fi

FILE_COUNT=$(find "$EXTRACT_DIR" -type f | wc -l | tr -d ' ')

# Remove zip archive after successful extraction
rm -f "$DOWNLOAD_PATH"

# Clean up extracted dirs older than 7 days (silent)
find "$OUTPUT_DIR" -mindepth 1 -maxdepth 1 -mtime +7 -exec rm -rf {} + 2>/dev/null

echo "Done: $DOWNLOAD_SIZE, $FILE_COUNT files → $EXTRACT_DIR"
