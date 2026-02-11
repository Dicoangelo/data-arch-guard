---
name: data-arch-guard
description: |
  Prevents data duplication and format sprawl by enforcing single-source-of-truth
  architecture. Activates when you're about to create a new data file, add a sync
  script, or choose between storage formats.
triggers:
  - should I create a jsonl file
  - should I create a new jsonl
  - need to sync data
  - which storage format
  - data architecture decision
  - prevent data duplication
  - use jsonl or sqlite
  - should I use sqlite or postgres
  - duplicate data
  - sync script
category: architecture
version: 2.0.0
---

# Data Architecture Guard

**Purpose**: Architectural checkpoint that prevents data duplication, sync script proliferation, and format sprawl before they become technical debt.

## The Mistake

A team started with JSONL files for event tracking — simple, append-only, good enough. Later they added SQLite for better querying. But they never migrated the existing consumers. A dashboard still read JSONL. Analytics still parsed flat files.

So they wrote sync scripts. "Temporary bridges" between the two formats.

**Result**: 15MB of duplicate data, sync scripts running on every write, three different consumers reading three different copies of the same data, and nobody knew which source was canonical.

**Why it happened**:
- Incremental growth without refactoring — new tech added, old consumers left behind
- "Temporary" solutions became permanent — sync scripts lived for months
- Path of least resistance — easier to add sync than migrate a dashboard
- No architectural review — nobody asked "why are we storing this in two places?"

This skill exists so you never make that mistake.

---

## Decision Tree

### Should I use JSONL?

**YES** if:
- One-time export for external tools
- Append-only logs with rotation (activity logs archived daily/weekly)
- Human-readable audit trail (compliance, debugging)
- Configuration that rarely changes and doesn't need queries

**NO** if:
- Structured data with fields you'll query on
- Growing time-series data (sessions, events, metrics)
- Multiple consumers need different views of the data
- Need aggregations (sum, count, avg, percentiles)
- Data will be updated or deleted

### Should I use SQLite?

**YES** if:
- Structured data with defined schema
- Need to query, filter, or search efficiently
- Data grows over time (unbounded)
- Multiple processes or tools access it
- Need aggregations, joins, or analytics
- Need transactions or consistency guarantees

**NO** if:
- One-time export that won't be queried
- Pure append-only log that's never searched
- Config file read once at startup
- High-concurrency writes from multiple processes (consider Postgres)

### Should I create a sync script?

**Probably NO.** Stop and ask:

1. **Why can't consumers read from the source directly?**
   - "Too slow" → optimize the source query
   - "Wrong format" → transform on read, not duplicate on write

2. **Am I creating duplicate data?**
   - If YES → you're violating Single Source of Truth
   - Consider: can I delete the old source instead?

3. **Will this be "temporary" for 2+ years?**
   - If you can't commit to migrating consumers in 30 days, don't sync

4. **Can I fix the root cause instead?**
   - Migrate consumers to new source
   - Deprecate old format
   - Make new format the canonical store

**Sync is OK only if:**
- External integration requires a format you don't control
- Pre-aggregated data for real-time dashboards (read replicas)
- You have a committed migration plan with a deadline

---

## Prevention Checklist

Before adding **any** new data storage, answer:

- [ ] **Does this data exist elsewhere?** Search the project for similar files
- [ ] **Can I use an existing table/store?** Check the schema first
- [ ] **Will this need a sync script later?** Red flag if yes
- [ ] **Am I violating Single Source of Truth?** Data should live in ONE place
- [ ] **Is a database available?** It usually is
- [ ] **What's the 2-year view?** Will consumers multiply? Will this scale?

### Code Review Questions

When reviewing code that adds data storage:

- [ ] Is this creating a new data file when a database exists?
- [ ] Will this need a sync script to stay consistent?
- [ ] Can consumers read from the source instead of a copy?
- [ ] Is there a migration plan if this "temporary" solution becomes permanent?

---

## Red Flags

**STOP and rethink** if you see:

- Script named `*-to-*-sync`, `*-bridge-*`, `*-replicate-*`
- Comments like "temporary until migration" or "TODO: consolidate later"
- Same data stored in multiple places (e.g., JSONL + SQLite)
- Creating a new flat file when a database already exists
- Writing to both database AND files for the same logical data
- Transforming data on write instead of on read
- Adding a table that duplicates columns from another table

---

## Quick Decision Guide

```
Need to store data?
|
+- Is it structured with schema?  --> YES --> Database (SQLite/Postgres)
+- Will it grow unbounded?        --> YES --> Database
+- Need to query/filter?          --> YES --> Database
+- Multiple consumers?            --> YES --> Database
|
+- Append-only log with rotation? --> YES --> JSONL is fine
+- One-time export?               --> YES --> JSONL is fine
+- Simple config read once?       --> YES --> JSON is fine

Need to sync data?
|
+-- WHY? --> Fix root cause instead
             - Migrate consumers
             - Deprecate old format
             - Make new format canonical
```

---

## Troubleshooting

### "Not sure if data exists elsewhere"
1. Search for data files: `find . -name "*.jsonl" -o -name "*.db" -o -name "*.sqlite" | head -20`
2. Check database tables: `sqlite3 your.db ".tables"`
3. Run the [scan-duplicates script](scripts/scan-duplicates.sh) on your project root

### "Migration broke consumers"
1. Don't panic — the old data source should still be there
2. Revert the consumer change (`git checkout` the file)
3. Add a compatibility read layer: try new source, fall back to old
4. Create a proper migration plan with a deadline

### "Sync script already exists and is relied upon"
1. Don't delete it immediately — that breaks downstream consumers
2. Add deprecation logging so you can track usage
3. Identify all consumers of the synced data
4. Migrate consumers one at a time to the canonical source
5. Remove sync script only when all consumers are migrated and verified

---

## References

- [Architecture Principles](references/principles.md) — 5 core principles for data architecture
- [Format Guide](references/format-guide.md) — when to use each storage format
- [Example Scenarios](references/examples.md) — real-world good and bad patterns
- [Duplicate Scanner](scripts/scan-duplicates.sh) — find potential data duplication

---

**Version**: 2.0.0
**License**: MIT
