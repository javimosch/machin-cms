# machin-cms — an agent-first, database-agnostic headless CMS, in one MFL binary

A lightweight, CLI-based, **agent-first** alternative to Strapi: define collection
schemas, CRUD data, manage RBAC (users / roles / permissions), and expose chosen
collections through a REST API **daemon** — all from one static native binary, in pure
[MFL](https://github.com/javimosch/machin). No Node, no cgo, no ORM.

**Database-agnostic** — the same CLI and API run over **SQLite, MySQL/MariaDB, or
MongoDB**, selected with one env var (`MACHCMS_STORE`). A collection is a *table*
(sqlite/mysql, columns from the schema) or a *collection* (mongo); every document gets a
uniform string `_id`. The data layer is [`src/store.src`](src/store.src) over machin's
pure-MFL drivers.

```bash
MACHCMS_STORE=sqlite ./machcms data list articles    # a file
MACHCMS_STORE=mysql  ./machcms data list articles    # MariaDB/MySQL
MACHCMS_STORE=mongo  ./machcms data list articles    # MongoDB — identical output
```

## Agent-first contract

Designed per [agent-friendly CLI principles](https://www.infoq.com/articles/ai-agent-cli/)
— built for programmatic consumption:

- **stdout = the answer**, always JSON: `{"ok":true,"version":"1.0","data":...}`
- **stderr = errors/logs**, always JSON: `{"ok":false,"error":{"code","type","message"}}`
- **semantic exit codes** — `0` ok · `80–89` input/validation · `90–99` resource (not found / exists) · `100–109` integration (db/auth) · `110–119` internal
- **non-interactive** (no prompts), deterministic, composable subcommands
- **introspectable** — `machcms help-json` emits the command map + exit-code table

```bash
machcms data list articles | jq '.data[] | select(.views > 10) | .title'
machcms data create articles title=Hi views=3 || echo "exit $?: handle by code"
```

## Quick start

```bash
./build.sh                                    # -> ./machcms  (needs machin v0.72.0+ + zig-free; just a C compiler)
# default store is sqlite (a file) — no server needed; or set MACHCMS_STORE=mysql|mongo

machcms init                                  # provision users/roles/permissions + an admin token
machcms schema define articles title:string views:int published:bool
machcms data create articles title="Hello" views=42 published=true
machcms data list articles

# RBAC + expose a collection through the API daemon
machcms role add editor
machcms grant editor articles read,create
machcms user add bob editor                   # -> {"username":"bob","token":"…"}
machcms schema expose articles read,create

machcms daemon start 7700                      # spawns a detached REST API daemon
curl -H "Authorization: Bearer <bob-token>" http://127.0.0.1:7700/api/articles   # read (allowed)
curl -X POST -H "Authorization: Bearer <bob-token>" -d "title=Via API&views=9&published=true" \
     http://127.0.0.1:7700/api/articles        # create (allowed); no/foreign token -> 403
machcms daemon status 7700
machcms daemon stop 7700
```

### Storage backends

Pick with `MACHCMS_STORE` (`sqlite` default · `mysql` · `mongo`). Config via env:

| Backend | `MACHCMS_DB` | host / port / user / pass |
|---|---|---|
| `sqlite` | the database **file** (default `machcms.db`) | — |
| `mysql` | database name | `MACHCMS_HOST` · `MACHCMS_PORT` (3306) · `MACHCMS_USER` · `MACHCMS_PASS` |
| `mongo` | database name | `MACHCMS_HOST` · `MACHCMS_PORT` (27017) · `MACHCMS_USER` · `MACHCMS_PASS` (SCRAM) |

The identical `init → schema → data → rbac → expose → daemon → API` flow is verified on
all three.

## Commands

```
machcms
  init                                  provision core RBAC collections + an admin token
  schema define <coll> <field:type>…    create/update a schema (types: string|int|float|bool)
  schema list | get <coll>
  schema expose <coll> <actions>        mark exposed by the daemon (actions: read,create)
  schema unexpose <coll>
  data create <coll> <field=value>…     insert, validated against the schema
  data list <coll> | get <coll> <id>    get/delete address a document by its _id
  data delete <coll> <id>
  role add <name> | role list
  grant <role> <coll> <actions>         permission: role -> collection -> actions
  user add <username> <role>            -> a bearer token; user list
  daemon start|stop|status [port]       the REST API for exposed collections
  serve [port]                          the daemon body (used by `daemon start`)
  help-json | version
```

## Built-in collections

`init` provisions the **RBAC core**: `users` (`username`, `role`, `token`), `roles`
(`name`), and `permissions` (`role`, `collection`, `actions`). The seeded **`admin`**
role bypasses permission checks; every other role is gated by its `permissions` rows.
The API daemon authenticates a `Bearer <token>` → user → role → permissions before any
read/create on an exposed collection.

## How it works

State lives in the chosen store — schemas in a `_schemas` collection/table, RBAC in
`users`/`roles`/`permissions`, content in your defined collections. The CLI and the
daemon share the same store. [`src/store.src`](src/store.src) is the abstraction: it
maps each operation to the active backend (a parameterized `INSERT` for sqlite, an
escaped statement for mysql, a BSON document for mongo) and every backend returns JSON
rows, so the rest of the CMS is backend-blind. `daemon start` spawns `machcms serve
<port>` detached (via the `system` builtin); `stop` hits an internal `/_shutdown`;
`status` probes `/_health` — no PID files or signals.

Built on machin's pure-MFL drivers —
[`framework/mysql.src`](https://github.com/javimosch/machin/blob/main/framework/mysql.src),
[`mongo.src` + `bson.src`](https://github.com/javimosch/machin/blob/main/framework), the
SQLite builtins, and [`machweb.src`](https://github.com/javimosch/machin/blob/main/framework/machweb.src).

## v1 scope

A working foundation, honest about its edges:
- The daemon is **pooled and parallel across all backends**: it opens a pool of 8
  connections (8 sqlite handles / 8 mysql / 8 mongo) and serves each request on its own,
  so parallel API requests run concurrently — verified at 40 concurrent read+create
  requests on SQLite, MySQL, and MongoDB. (SQLite uses WAL + a busy-timeout for
  concurrent readers + graceful writer serialization.)
- `get`/`find`/permission lookups **push the filter down to the backend** (a `WHERE _id`/
  field clause, or a Mongo filter) — no full-collection scans. `list` still returns the
  whole collection (paginate it next).
- MySQL uses `mysql_native_password` (text protocol); users carry a bearer token, not a
  password hash.

Built with [machin](https://github.com/javimosch/machin) · part of
[awesome-machin](https://github.com/javimosch/awesome-machin).
