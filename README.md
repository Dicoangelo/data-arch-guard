# data-arch-guard

**A Claude Code skill that prevents data architecture mistakes before they become technical debt.**

Stop yourself from creating duplicate data stores, unnecessary sync scripts, and format sprawl. This skill activates automatically when you're about to make a storage decision and guides you toward single-source-of-truth architecture.

## The Origin Story

This skill exists because I made the mistake it prevents.

I started a project with JSONL files for event tracking. Simple, append-only, good enough. Then I added SQLite for better querying. But I never migrated the existing consumers. The dashboard still read JSONL. Analytics still parsed flat files.

So I wrote sync scripts. "Temporary bridges." The result: **15MB of duplicate data**, sync scripts running on every write, three consumers reading three copies of the same data, and nobody knew which source was canonical.

It took days to untangle. This skill makes sure you never have to.

## What It Does

When you ask Claude Code about data storage — "should I use JSONL or SQLite?", "should I sync this data?", "which format for events?" — `data-arch-guard` activates and provides:

- **Decision tree** — JSONL vs SQLite vs JSON, with clear YES/NO criteria
- **Prevention checklist** — 6 questions to answer before adding any new data store
- **Red flags** — patterns that signal you're about to create technical debt
- **Quick decision flowchart** — ASCII flow for fast decisions
- **Duplicate scanner** — a bash script that finds potential data duplication in any project

## Installation

### Option 1: Download and install (recommended)

1. Download this repo as a ZIP (or clone it)
2. Copy the skill folder to your Claude Code skills directory:

```bash
# Create the skills directory if it doesn't exist
mkdir -p ~/.claude/skills

# Copy the skill
cp -r data-arch-guard ~/.claude/skills/data-arch-guard

# Make the scanner executable
chmod +x ~/.claude/skills/data-arch-guard/scripts/scan-duplicates.sh
```

3. Restart Claude Code — the skill loads automatically

### Option 2: Clone directly

```bash
git clone https://github.com/Dicoangelo/data-arch-guard.git ~/.claude/skills/data-arch-guard
chmod +x ~/.claude/skills/data-arch-guard/scripts/scan-duplicates.sh
```

## Usage

The skill activates automatically when you ask Claude Code questions like:

- "Should I create a JSONL file for tracking events?"
- "Should I use SQLite or JSONL?"
- "I need to sync data between two stores"
- "Which storage format should I use?"

You can also invoke it directly with `/data-arch-guard`.

### Duplicate Scanner

Run the included script to audit any project for data architecture issues:

```bash
# Scan current directory
bash ~/.claude/skills/data-arch-guard/scripts/scan-duplicates.sh .

# Scan a specific project
bash ~/.claude/skills/data-arch-guard/scripts/scan-duplicates.sh /path/to/project
```

The scanner finds:
- Same data stored in multiple formats (JSONL + SQLite)
- Sync/bridge scripts that indicate duplication
- Oversized JSONL files that should be in a database
- JSON files that have grown beyond config size

## What's Inside

```
data-arch-guard/
├── SKILL.md                          # Core skill (triggers, decision tree, checklists)
├── references/
│   ├── examples.md                   # Real-world good and bad patterns
│   ├── principles.md                 # 5 architecture principles (SSOT, Database First, etc.)
│   └── format-guide.md              # When to use SQLite vs JSONL vs JSON vs Redis vs Postgres
└── scripts/
    └── scan-duplicates.sh            # Finds potential data duplication in any project
```

## The Core Decision

```
Need to store data?
│
├─ Structured with schema?    → Database
├─ Will it grow unbounded?    → Database
├─ Need to query/filter?      → Database
├─ Multiple consumers?        → Database
│
├─ Append-only log?           → JSONL is fine
├─ One-time export?           → JSONL is fine
└─ Simple config?             → JSON is fine

Need to sync data?
│
└─ WHY? → Fix root cause instead
```

## License

MIT
