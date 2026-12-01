#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT_PLIST="${ROOT_DIR}/VanChess/Resources/SupabaseConfig.plist"

mkdir -p "$(dirname "${OUT_PLIST}")"

SUPABASE_URL_VAL="${SUPABASE_URL:-}"
SUPABASE_ANON_KEY_VAL="${SUPABASE_ANON_KEY:-}"

xml_escape() {
  local s="$1"
  s="${s//&/&amp;}"
  s="${s//</&lt;}"
  s="${s//>/&gt;}"
  printf '%s' "$s"
}

URL_ESC="$(xml_escape "${SUPABASE_URL_VAL}")"
KEY_ESC="$(xml_escape "${SUPABASE_ANON_KEY_VAL}")"

cat > "${OUT_PLIST}" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>SUPABASE_URL</key>
    <string>${URL_ESC}</string>
    <key>SUPABASE_ANON_KEY</key>
    <string>${KEY_ESC}</string>
</dict>
</plist>
EOF

if [[ -n "${SUPABASE_URL_VAL}" && -n "${SUPABASE_ANON_KEY_VAL}" ]]; then
  echo "Generated ${OUT_PLIST} (configured)."
else
  echo "Generated ${OUT_PLIST} (unconfigured; online features will show setup notice)."
fi
