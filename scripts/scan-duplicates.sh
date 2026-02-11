#!/usr/bin/env bash
# scan-duplicates.sh — Find potential data duplication in a project
#
# Usage: scan-duplicates.sh [directory]
#        scan-duplicates.sh .
#        scan-duplicates.sh /path/to/project
#
# Scans for .jsonl, .sqlite, .db, .json data files, groups them by
# likely data type, and flags potential duplicates.

set -euo pipefail

TARGET="${1:-.}"

if [ ! -d "$TARGET" ]; then
  echo "Error: '$TARGET' is not a directory"
  echo "Usage: scan-duplicates.sh [directory]"
  exit 1
fi

# Colors (disabled if not a terminal)
if [ -t 1 ]; then
  RED='\033[0;31m'
  YELLOW='\033[1;33m'
  GREEN='\033[0;32m'
  CYAN='\033[0;36m'
  BOLD='\033[1m'
  NC='\033[0m'
else
  RED='' YELLOW='' GREEN='' CYAN='' BOLD='' NC=''
fi

echo -e "${BOLD}Data Architecture Scanner${NC}"
echo -e "Scanning: ${CYAN}$(cd "$TARGET" && pwd)${NC}"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

# Find all data files (exclude node_modules, .git, vendor, __pycache__)
DATA_FILES=$(find "$TARGET" \
  -not -path '*/node_modules/*' \
  -not -path '*/.git/*' \
  -not -path '*/vendor/*' \
  -not -path '*/__pycache__/*' \
  -not -path '*/venv/*' \
  -not -path '*/.venv/*' \
  \( -name '*.jsonl' -o -name '*.sqlite' -o -name '*.sqlite3' -o -name '*.db' -o -name '*.json' \) \
  -type f 2>/dev/null | sort)

if [ -z "$DATA_FILES" ]; then
  echo -e "${GREEN}No data files found. Clean project!${NC}"
  exit 0
fi

# Count by type
JSONL_COUNT=$(echo "$DATA_FILES" | grep -c '\.jsonl$' || true)
SQLITE_COUNT=$(echo "$DATA_FILES" | grep -cE '\.(sqlite3?|db)$' || true)
JSON_COUNT=$(echo "$DATA_FILES" | grep -c '\.json$' || true)

echo -e "${BOLD}File counts:${NC}"
echo "  JSONL files:  $JSONL_COUNT"
echo "  SQLite/DB:    $SQLITE_COUNT"
echo "  JSON files:   $JSON_COUNT"
echo ""

# Flag 1: Same base name in multiple formats
echo -e "${BOLD}Checking for same data in multiple formats...${NC}"
DUPLICATES_FOUND=0

# Extract base names (without extension) and find duplicates
echo "$DATA_FILES" | while read -r f; do
  basename "$f" | sed 's/\.\(jsonl\|sqlite3\?\|db\|json\)$//'
done | sort | uniq -d | while read -r base; do
  if [ -n "$base" ]; then
    DUPLICATES_FOUND=1
    echo -e "  ${RED}DUPLICATE:${NC} '$base' exists in multiple formats:"
    echo "$DATA_FILES" | grep "/${base}\." | while read -r match; do
      SIZE=$(du -h "$match" 2>/dev/null | cut -f1)
      echo "    - $match ($SIZE)"
    done
    echo ""
  fi
done

# Flag 2: JSONL files alongside databases
if [ "$JSONL_COUNT" -gt 0 ] && [ "$SQLITE_COUNT" -gt 0 ]; then
  echo -e "${YELLOW}WARNING:${NC} Project has both JSONL files and databases."
  echo "  This may indicate data duplication. Check if JSONL data should be in the database."
  echo ""
  echo "  JSONL files:"
  echo "$DATA_FILES" | grep '\.jsonl$' | while read -r f; do
    SIZE=$(du -h "$f" 2>/dev/null | cut -f1)
    LINES=$(wc -l < "$f" 2>/dev/null | tr -d ' ')
    echo "    $f ($SIZE, $LINES lines)"
  done
  echo ""
  echo "  Databases:"
  echo "$DATA_FILES" | grep -E '\.(sqlite3?|db)$' | while read -r f; do
    SIZE=$(du -h "$f" 2>/dev/null | cut -f1)
    echo "    $f ($SIZE)"
    # Try to list tables if sqlite3 is available
    if command -v sqlite3 &>/dev/null; then
      TABLES=$(sqlite3 "$f" ".tables" 2>/dev/null || echo "(could not read)")
      if [ -n "$TABLES" ]; then
        echo "      Tables: $TABLES"
      fi
    fi
  done
  echo ""
fi

# Flag 3: Sync scripts
echo -e "${BOLD}Checking for sync scripts...${NC}"
SYNC_SCRIPTS=$(find "$TARGET" \
  -not -path '*/node_modules/*' \
  -not -path '*/.git/*' \
  -not -path '*/vendor/*' \
  -type f \( -name '*sync*' -o -name '*bridge*' -o -name '*replicate*' -o -name '*-to-*' \) \
  2>/dev/null | grep -vE '\.(md|txt|log)$' || true)

if [ -n "$SYNC_SCRIPTS" ]; then
  echo -e "  ${RED}FOUND sync/bridge scripts:${NC}"
  echo "$SYNC_SCRIPTS" | while read -r f; do
    echo "    - $f"
  done
  echo ""
  echo "  These may indicate data duplication. Consider:"
  echo "  - Can consumers read from the source directly?"
  echo "  - Is there a migration plan to eliminate the sync?"
else
  echo -e "  ${GREEN}No sync scripts found.${NC}"
fi
echo ""

# Flag 4: Large JSONL files that should probably be in a database
echo -e "${BOLD}Checking for oversized JSONL files...${NC}"
OVERSIZED=0
echo "$DATA_FILES" | grep '\.jsonl$' | while read -r f; do
  LINES=$(wc -l < "$f" 2>/dev/null | tr -d ' ')
  if [ "$LINES" -gt 10000 ]; then
    OVERSIZED=1
    SIZE=$(du -h "$f" 2>/dev/null | cut -f1)
    echo -e "  ${YELLOW}LARGE:${NC} $f ($SIZE, $LINES lines)"
    echo "    Consider migrating to SQLite for queryability and performance."
  fi
done

if [ "$OVERSIZED" -eq 0 ] 2>/dev/null; then
  echo -e "  ${GREEN}No oversized JSONL files.${NC}"
fi
echo ""

# Flag 5: JSON files that look like growing data (not config)
echo -e "${BOLD}Checking JSON files for potential misuse...${NC}"
echo "$DATA_FILES" | grep '\.json$' | while read -r f; do
  # Skip package.json, tsconfig.json, and other obvious config
  BASE=$(basename "$f")
  case "$BASE" in
    package.json|package-lock.json|tsconfig*.json|.eslintrc.json|composer.json|*.config.json)
      continue ;;
  esac

  SIZE_BYTES=$(stat -f%z "$f" 2>/dev/null || stat -c%s "$f" 2>/dev/null || echo 0)
  if [ "$SIZE_BYTES" -gt 1048576 ]; then  # > 1MB
    SIZE=$(du -h "$f" 2>/dev/null | cut -f1)
    echo -e "  ${YELLOW}LARGE JSON:${NC} $f ($SIZE)"
    echo "    JSON files > 1MB usually belong in a database."
  fi
done
echo ""

# Summary
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo -e "${BOLD}Recommendations:${NC}"
echo ""
if [ "$JSONL_COUNT" -gt 0 ] && [ "$SQLITE_COUNT" -gt 0 ]; then
  echo "  1. Review JSONL files alongside databases — consolidate where possible"
fi
if [ -n "$SYNC_SCRIPTS" ]; then
  echo "  2. Evaluate sync scripts — migrate consumers to read from source"
fi
echo "  - Run with a specific subdirectory to narrow results"
echo "  - See 'references/principles.md' for architecture guidelines"
echo ""
