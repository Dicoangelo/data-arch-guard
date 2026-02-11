# Example Scenarios

Real-world patterns — good and bad — for data architecture decisions.

---

## Good: SQLite for Analytics Events

**Question**: "Should I log tool usage to JSONL or SQLite?"

**Answer**: SQLite. Reasons:
- Structured data (tool name, timestamp, success/failure, duration)
- Will grow over time (unbounded)
- Need to query (success rates, usage patterns, time ranges)
- Multiple consumers (dashboard, analytics, debugging scripts)

**Implementation**:
```sql
CREATE TABLE tool_events (
  id INTEGER PRIMARY KEY,
  tool_name TEXT NOT NULL,
  timestamp INTEGER NOT NULL,
  success INTEGER NOT NULL,
  duration_ms INTEGER,
  context TEXT
);

-- Fast lookups by tool and time range
CREATE INDEX idx_tool_events_name ON tool_events(tool_name);
CREATE INDEX idx_tool_events_ts ON tool_events(timestamp);
```

**Why not JSONL**: You'd end up parsing the entire file to answer "what's the success rate of tool X this week?" With SQLite, that's one query.

---

## Bad: Creating a Sync Script Between Formats

**Question**: "Dashboard reads JSONL but we moved to SQLite. Should I sync?"

**Answer**: No. Migrate the dashboard. Reasons:
- Sync creates duplicate data (violates SSOT)
- "Temporary" sync will live for years
- Better to fix root cause (update dashboard to read SQLite)

**Bad approach**:
```bash
#!/bin/bash
# sync-sessions-to-jsonl.sh
# "Temporary" — TODO: remove after dashboard migration
sqlite3 app.db "SELECT * FROM sessions" | while read row; do
  echo "$row" >> sessions.jsonl
done
```

**Better approach**:
```javascript
// OLD: Read from JSONL
const sessions = readJSONL('sessions.jsonl')

// NEW: Read from SQLite (same query, better performance)
const sessions = db.prepare(
  'SELECT * FROM sessions ORDER BY timestamp DESC LIMIT 100'
).all()
```

---

## Good: JSONL for Audit Log

**Question**: "Should I store compliance audit events in SQLite?"

**Answer**: JSONL is fine here. Reasons:
- Append-only log (no queries during normal operation)
- Rotates daily/weekly (bounded size per file)
- Human-readable for manual review and compliance audits
- Immutable records — line-by-line integrity (no accidental updates)

**Implementation**:
```bash
# Append to daily audit log
echo "{\"action\":\"$action\",\"user\":\"$user\",\"ts\":$(date +%s)}" \
  >> "audit-$(date +%Y%m%d).jsonl"

# Rotate logs older than 90 days to cold storage
find ./audit-logs -name 'audit-*.jsonl' -mtime +90 -exec gzip {} \;
```

**When to reconsider**: If auditors start asking questions like "show me all DELETE actions by user X in Q3" — that's a query, and you should move to a database.

---

## Bad: Redis Cache + Postgres Divergence

**Question**: "We cache user profiles in Redis for speed. Now the cache has fields that Postgres doesn't."

**Problem**: Redis started as a read cache but became a write-through store for "hot" fields like `last_seen` and `online_status`. Now:
- Some fields only exist in Redis (never persisted)
- Some fields exist in both (which is canonical?)
- Cache invalidation bugs cause stale data
- If Redis restarts, "hot" fields are lost

**Fix**:
1. **Identify which store is canonical** — Postgres for persistent data, Redis for ephemeral only
2. **Move any persistent data back to Postgres**: `last_seen` belongs in the database
3. **Redis should only hold**: session tokens, rate limits, truly ephemeral state
4. **Rule**: If losing the data on Redis restart is unacceptable, it doesn't belong in Redis

```sql
-- Move last_seen back to Postgres where it belongs
ALTER TABLE users ADD COLUMN last_seen TIMESTAMP;
UPDATE users SET last_seen = NOW() WHERE id = $1;

-- Redis keeps only ephemeral data
-- SET user:123:online true EX 300  (expires in 5 min, loss is OK)
```

---

## Bad: MongoDB + Flat File Exports

**Question**: "We export MongoDB collections to CSV nightly for the analytics team."

**Problem**: The CSV export:
- Creates a second copy of every record (storage waste)
- Is always stale by up to 24 hours
- Requires a cron job that breaks silently when schema changes
- Analytics team builds dashboards on the CSV, not the source

**Fix**:
1. **Give analytics team read access to MongoDB** (read replica if needed)
2. **Use MongoDB's aggregation pipeline** for analytics queries directly
3. **If they need SQL**: Use a MongoDB BI Connector or sync to a read replica
4. **Delete the CSV export** and the cron job

```javascript
// BAD: Nightly CSV export cron
// mongoexport --collection=orders --type=csv --out=/data/orders.csv

// GOOD: Analytics reads from source (or read replica)
db.orders.aggregate([
  { $match: { created: { $gte: startOfMonth } } },
  { $group: { _id: "$status", count: { $sum: 1 }, revenue: { $sum: "$total" } } }
])
```

---

## Good: JSON for Application Config

**Question**: "Should I store feature flags in SQLite?"

**Answer**: JSON is fine. Reasons:
- Read once at startup (or on file change)
- Small, bounded data (tens of keys, not thousands)
- Human-editable (developers change flags by hand)
- No queries needed — just key lookup

**Implementation**:
```json
{
  "features": {
    "dark_mode": true,
    "beta_dashboard": false,
    "max_upload_mb": 50
  }
}
```

**When to reconsider**: If you need per-user flags, A/B testing, or flag changes without restart — that's a database use case (or a feature flag service).
