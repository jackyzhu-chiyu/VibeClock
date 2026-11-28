#!/bin/zsh
set -euo pipefail

CLI_DIR="$HOME/.gemini/antigravity-cli"
SCRIPT_FILE="$CLI_DIR/statusline.sh"
SETTINGS_FILE="$CLI_DIR/settings.json"
CACHE_FILE="$CLI_DIR/quota-cache.json"

mkdir -p "$CLI_DIR"

cat <<'EOF' > "$SCRIPT_FILE"
#!/bin/sh
set -eu
CLI_DIR="$HOME/.gemini/antigravity-cli"
CACHE_FILE="$CLI_DIR/quota-cache.json"
mkdir -p "$CLI_DIR"

PAYLOAD="$(cat)"
if [ -n "$PAYLOAD" ]; then
  printf '%s' "$PAYLOAD" | /usr/bin/python3 -c '
import json, os, sys, time
raw = sys.stdin.read()
try:
    data = json.loads(raw)
except Exception:
    sys.exit(0)
data["_cached_at"] = int(time.time())
tmp = os.path.expanduser("~/.gemini/antigravity-cli/quota-cache.json.tmp")
dst = os.path.expanduser("~/.gemini/antigravity-cli/quota-cache.json")
with open(tmp, "w", encoding="utf-8") as f:
    json.dump(data, f, ensure_ascii=False)
os.replace(tmp, dst)
quota = data.get("quota") or {}
parts = []
for k in sorted(quota.keys()):
    b = quota[k] or {}
    if b.get("disabled"):
        continue
    rf = b.get("remaining_fraction")
    if isinstance(rf, (int, float)):
        parts.append(f"{k}:{round(rf * 100)}%")
tier = data.get("plan_tier") or "AGY"
if parts:
    print(f"{tier} | " + " ".join(parts[:3]))
'
fi
EOF

chmod +x "$SCRIPT_FILE"

/usr/bin/python3 -c '
import json, os
p = os.path.expanduser("~/.gemini/antigravity-cli/settings.json")
data = {}
if os.path.exists(p):
    with open(p, "r", encoding="utf-8") as f:
        try:
            data = json.load(f)
        except Exception:
            data = {}
data["statusLine"] = {
    "type": "command",
    "command": os.path.expanduser("~/.gemini/antigravity-cli/statusline.sh"),
    "enabled": True,
    "padding": 0,
    "stack_with_default": False
}
with open(p, "w", encoding="utf-8") as f:
    json.dump(data, f, indent=2, ensure_ascii=False)
'

echo "Configured agy statusLine hook at $SCRIPT_FILE and $SETTINGS_FILE"
