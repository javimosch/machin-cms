# machin-cms — an agent-first headless CMS, in one MFL binary

A lightweight, CLI-based, **agent-first** alternative to Strapi: define collection
schemas, CRUD data, manage RBAC (users / roles / permissions), and expose chosen
collections through a REST API **daemon** — all from one static native binary, backed
by MongoDB, in pure [MFL](https://github.com/javimosch/machin). No Node, no cgo, no ORM.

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
docker run -d -p 27017:27017 mongo:7          # a MongoDB to back it
./build.sh                                    # -> ./machcms  (needs machin v0.69.0+)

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

Config via env: `MACHCMS_DB` (default `machcms`), `MACHCMS_MONGO_HOST` / `_PORT` /
`_USER` / `_PASS` (SCRAM auth when user is set).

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

State lives entirely in MongoDB — schemas in a `_schemas` collection, RBAC in
`users`/`roles`/`permissions`, content in your defined collections. The CLI and the
daemon share the same store. `daemon start` spawns `machcms serve <port>` detached
(via the `system` builtin); `stop` hits an internal `/_shutdown`; `status` probes
`/_health` — no PID files or signals.

Built on machin's [`framework/mongo.src` + `bson.src`](https://github.com/javimosch/machin/blob/main/framework)
(the OP_MSG + BSON driver — SCRAM auth, doubles, pagination) and
[`machweb.src`](https://github.com/javimosch/machin/blob/main/framework/machweb.src).

## v1 scope

A working foundation, honest about its edges:
- The daemon is **concurrency-safe**: it serves each request on a connection from a
  Mongo **pool** (8 connections), so parallel API requests never interleave — verified
  at 50 concurrent read+create requests.
- `data get`/`delete` address a document by its `_id` (the driver builds an ObjectId
  from the hex), but `list`/permission lookups still scan the collection (no
  server-side filter yet) — great for config-scale data, not for millions of rows.
- Users carry a bearer token, not a password hash.

Built with [machin](https://github.com/javimosch/machin) · part of
[awesome-machin](https://github.com/javimosch/awesome-machin).
