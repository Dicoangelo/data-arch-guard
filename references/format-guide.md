# Storage Format Guide

When to use each format — with trade-offs, not just rules.

---

## Quick Reference

| Use Case | Format | Why |
|----------|--------|-----|
| Session outcomes, events, metrics | SQLite / Postgres | Queryable, aggregatable, grows over time |
| Append-only activity log | JSONL | Simple append, rotates, no queries needed |
| Application config | JSON | Small, human-editable, read once at startup |
| One-time data export | JSONL or CSV | Human-readable, portable, interoperable |
| Analytics dashboard data | Database | Aggregations, joins, filters, indexes |
| API response cache | Database or Redis | TTL, queries, size management |
| Audit trail (compliance) | JSONL | Immutable, append-only, line-by-line integrity |
| User-facing feature flags | Database | Per-user, queryable, no restart needed |
| Ephemeral state (sessions, locks) | Redis / memory | Fast, auto-expires, loss is acceptable |
| Full-text search | SQLite FTS / Elasticsearch | Tokenized, ranked, fast |

---

## SQLite

**Best for**: Single-process applications, embedded analytics, local-first tools, CLI tools, prototypes.

**Strengths**:
- Zero configuration, no server needed
- Full SQL with joins, aggregations, window functions
- ACID transactions
- Single file — easy to back up and move
- Handles millions of rows comfortably
- FTS5 extension for full-text search

**Weaknesses**:
- Single writer at a time (WAL mode helps but doesn't solve)
- No built-in replication
- Not suitable for high-concurrency web servers
- No native network access (local file only)

**Use when**: You need queries but not a server. Most CLI tools, desktop apps, and prototypes should start here.

**Avoid when**: Multiple processes write concurrently, or you need network access from multiple machines.

---

## PostgreSQL

**Best for**: Production web applications, multi-user systems, data that needs high availability.

**Strengths**:
- High concurrency (MVCC)
- Replication, backups, point-in-time recovery
- Rich data types (JSONB, arrays, pgvector)
- Extensions ecosystem (PostGIS, pg_trgm, timescaledb)
- Mature tooling and monitoring

**Weaknesses**:
- Requires a running server
- More operational overhead than SQLite
- Overkill for single-user local tools

**Use when**: Production, multi-user, or when you need concurrent writes.

**Avoid when**: Local-only tool that doesn't need a server.

---

## JSONL (JSON Lines)

**Best for**: Append-only logs, audit trails, data interchange.

**Strengths**:
- Human-readable
- Append-only by nature (great for logs)
- Each line is independent (partial reads, streaming)
- Easy to process with `jq`, `grep`, standard Unix tools
- No schema enforcement (flexible, but also a weakness)

**Weaknesses**:
- No indexes — searching requires scanning entire file
- No aggregations without parsing everything
- No updates or deletes (append-only)
- Schema drift over time (field names change, no enforcement)
- Gets slow at 10K+ lines for any operation beyond append

**Use when**: You're writing logs that rotate, exporting data for another system, or creating audit trails.

**Avoid when**: You'll ever need to query, filter, or aggregate the data. If you're writing parsing code, you chose wrong.

---

## JSON

**Best for**: Configuration, small bounded datasets, API responses.

**Strengths**:
- Universal format — every language has a parser
- Human-readable and human-editable
- Good for config files, settings, feature flags
- Schema validation available (JSON Schema)

**Weaknesses**:
- Must read entire file to access any value
- No partial updates (rewrite entire file)
- Not suitable for growing data
- Concurrent writes corrupt the file

**Use when**: Config read at startup, small bounded data (<1MB), settings that humans edit by hand.

**Avoid when**: Data grows over time, multiple writers, or you need queries.

---

## Redis

**Best for**: Caching, ephemeral state, rate limiting, pub/sub.

**Strengths**:
- Extremely fast (in-memory)
- Built-in TTL (auto-expiry)
- Pub/sub for real-time notifications
- Atomic operations (counters, sets)

**Weaknesses**:
- Data loss on restart (unless persistence configured)
- Memory-bound (expensive for large datasets)
- Not a primary database — don't store data you can't afford to lose

**Use when**: Cache layer, session tokens, rate limiters, real-time counters.

**Avoid when**: You'd be upset if the data disappeared. If losing it means re-querying the source, Redis is fine. If losing it means data loss, use a database.

---

## Decision Flowchart

```
Is the data structured with fields/columns?
|
+-- YES: Will it grow unbounded over time?
|        |
|        +-- YES: Multiple concurrent writers?
|        |        |
|        |        +-- YES --> PostgreSQL
|        |        +-- NO  --> SQLite
|        |
|        +-- NO: How big?
|                 |
|                 +-- < 1MB, human-editable --> JSON
|                 +-- > 1MB, or needs queries --> SQLite
|
+-- NO: Is it append-only?
         |
         +-- YES: Need to query it?
         |        |
         |        +-- YES --> Database (you'll regret JSONL)
         |        +-- NO  --> JSONL with rotation
         |
         +-- NO: Is it ephemeral (OK to lose)?
                  |
                  +-- YES --> Redis / in-memory
                  +-- NO  --> Database
```
