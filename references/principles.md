# Architecture Principles for Data Storage

Five principles that prevent data duplication and format sprawl. These apply to any project, any stack, any scale.

---

## 1. Single Source of Truth (SSOT)

Each data point must exist in exactly **one** authoritative location.

**What it means**:
- Every piece of data has one canonical store
- Other systems read from that store (or a derived view of it)
- If you need the same data in two places, one is the source and the other is a cache/view with explicit invalidation

**Violation signals**:
- Two files/tables containing the same logical data
- Uncertainty about "which one is the real data?"
- Sync scripts that copy data between stores

**Example**:
```
BAD:  users.jsonl + users table in SQLite  (which is canonical?)
GOOD: users table in SQLite                (one source, query it)
GOOD: users in Postgres + Redis cache      (Postgres is source, Redis has TTL)
```

---

## 2. Database First

For structured data, start with a database. Not a flat file that you'll "migrate later."

**What it means**:
- If data has fields/columns, it belongs in a database from day one
- SQLite for single-process apps, Postgres for multi-process/production
- "We'll add a database later" means you'll write migration code AND sync code

**Why**:
- Databases give you queries, indexes, transactions, and schema enforcement for free
- Flat files give you append and read-all — everything else is custom code
- The migration from flat file to database always costs more than starting with a database

**Example**:
```
BAD:  events.jsonl → parse in Python → filter → aggregate (slow, fragile)
GOOD: events table → SELECT COUNT(*) WHERE type='error' AND ts > ? (fast, correct)
```

---

## 3. Write Once, Read Many

Don't create sync scripts. Transform data on read, not on write.

**What it means**:
- Data is written to one place
- If consumers need it in a different format, they transform on read
- Views, queries, and read adapters — not sync jobs

**Why sync scripts are dangerous**:
- They create duplicate data (violates SSOT)
- They add failure modes (what if sync fails silently?)
- They become permanent ("temporary bridge" that lives for years)
- They obscure the data flow (where did this data come from?)

**Example**:
```
BAD:  Write to DB → sync script → write to JSONL → dashboard reads JSONL
GOOD: Write to DB → dashboard queries DB directly
GOOD: Write to DB → API endpoint transforms to JSON on read
```

---

## 4. Use the Right Tool

Choose storage based on data characteristics, not familiarity.

| Characteristic | Right Tool |
|---------------|-----------|
| Structured, queryable, growing | Database (SQLite/Postgres) |
| Append-only, rotated, human-readable | JSONL |
| Small, bounded, human-editable | JSON |
| High-frequency ephemeral state | Redis/memory |
| Binary blobs, media files | Object storage / filesystem |
| Full-text search over documents | Search engine (Elasticsearch, SQLite FTS) |

**The test**: If you're writing parsing code to extract data from a flat file, you chose the wrong format. Databases parse for you.

---

## 5. Consolidate, Don't Proliferate

Before adding a new data store, check what already exists.

**What it means**:
- Search the project for existing `.db`, `.sqlite`, `.jsonl`, `.json` files
- Check existing database tables — your data might fit in one
- Adding a new store has a cost: one more thing to back up, migrate, and maintain

**The checklist**:
1. Does a database already exist in this project?
2. Can I add a table to it instead of a new file?
3. Is there an existing file that already captures similar data?
4. Will this new store need its own backup/rotation strategy?

**Example**:
```
BAD:  Project has app.db + sessions.jsonl + metrics.jsonl + errors.jsonl
GOOD: Project has app.db with sessions, metrics, and errors tables
```

**Rule of thumb**: If your project has more than 3 data files, you probably need consolidation, not another file.
