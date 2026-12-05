# UAT Portal

[![CI](https://github.com/jeffpoon-lang/UAT-Portal/actions/workflows/ci.yml/badge.svg)](https://github.com/jeffpoon-lang/UAT-Portal/actions/workflows/ci.yml)

A client portal for the last mile of a software project: **user acceptance testing, sign-off and maintenance**, with every sign-off sealed into a tamper-evident hash chain by a small Rust tool.

Built with **Ruby on Rails 8.1**, **Rust** and **Hotwire (Stimulus / Turbo)**, plus an OpenAI-powered triage of client feedback.

**Live:** [uat-portal-ur56.onrender.com](https://uat-portal-ur56.onrender.com) (free tier, so the first visit after a quiet spell takes about a minute to wake up)

**[Watch the 90-second demo](docs/demo.mp4)**: a failed round, a fix, a sealed sign-off, and a database edit caught by verification.

> 廣東話版本：[README.zh-HK.md](README.zh-HK.md)

| Client tests a round (mobile) | Sealed sign-off certificate | One-click chain verification |
| --- | --- | --- |
| ![Client UAT round](docs/screenshots/client-uat-round.png) | ![Sign-off certificate](docs/screenshots/sign-off-certificate.png) | ![Verify chain](docs/screenshots/verify-chain.png) |

The interface is in Cantonese because it is built for my own clients in Hong Kong.

## The problem

As a freelance developer I deliver websites and automation to small businesses. The end of every project used to look the same: test cases in a Word document, feedback scattered across WhatsApp, a sign-off PDF emailed back, and no clear answer when a client later says "I never approved that" or asks for a fourth round of changes that the contract does not cover.

UAT Portal replaces that with one place where:

- the client works through each test case and marks it pass, fail or blocked, with comments and screenshots;
- the number of UAT rounds is enforced by the contract, and extra rounds need an approved change request;
- the final sign-off freezes exactly what was tested and who approved it, in a record that cannot be quietly edited afterwards;
- after launch, the client raises maintenance tickets and receives a monthly report of the time spent.

## Features

- **Delivery phases**: each project moves through Requirement, Design, Development, SAT, UAT, Launch and Maintenance, shown as a progress bar to both sides.
- **IT test record**: before handing over, the developer records their own result on each test case (pass or fail, date, note), one by one or all unrecorded cases at once. The client sees "IT 已測通過" beside the cases that passed; unrecorded and failed ones stay internal. This is kept apart from the client's own results.
- **Client vs internal test cases**: each test case is either for the client to test or internal only. Technical checks the developer has already run (permissions, error handling, data safety) stay out of the client's rounds, so the client only tests what they would recognise from daily use.
- **Fix notes and notifications**: when the client reports a fail or a blocked case, the developer gets an email and the dashboard lists it. The developer writes what was fixed under that result: in an open round the case goes back to untested and the client is emailed to test it again; in a handed-back round the note shows beside the case in the next round. The client is also emailed when a new round opens, and the developer when a round is handed back or signed off.
- **After sign-off**: the client's project page lists the next steps (the certificate, go-live, tickets afterwards), and the developer moves the project into Maintenance with one button once it is live.
- **UAT rounds**: opening a round creates a result for every client test case. Failed or blocked results need a comment. The submit panel updates live through Turbo Streams as the client works.
- **Round limits and change requests**: allowed rounds = rounds in the contract + rounds added by approved change requests (`CR-CLIENT-001`).
- **Sealed sign-off**: when every test passes, the client signs with their full name. The results are frozen as canonical JSON, sealed by Rust and chained to the previous sign-off. The record is read-only and numbered `UAT-CLIENT-001`.
- **Chain verification**: one button re-checks every sign-off from the first to the last and reports exactly which record broke and why.
- **Maintenance tickets**: available after launch, with priority, screenshots and time logs that the client can read.
- **Monthly maintenance report**: tickets opened and resolved, time spent per ticket and work done, printable to PDF. Clients in maintenance get a 月報 tab in the portal and pick any month since maintenance began; the developer can preview the client's copy from the admin report.
- **Sign-offs made outside the portal**: when UAT was signed on paper or as a PDF, the developer records each statement (scope, signer, date, countersignature, text) and uploads the signed file. Marking one as the final acceptance closes UAT, so no more rounds are offered, and the client's project page shows the acceptance date and the statements. These records sit beside the sealed sign-offs, not in the hash chain, because their content was not frozen by the system.
- **System info page**: per project, the live URLs, admin back offices, third-party accounts (and whose name each is under), manuals and support contacts, grouped for the client on one page.
- **Retainer**: each client can have a monthly plan (fee, change rounds included, price per extra round, notice period). A *change* ticket uses one round; a *fault* ticket uses none. Once the month's rounds are used up, the client must tick a confirmation before opening another change, so extra charges are agreed in advance. The monthly report adds the fee, rounds used, extra rounds and the amount due, plus a "done this month / suggested next" note.
- **Notice and handover**: recording a notice of termination sets the end date from the notice period and lists a handover checklist. Each side ticks its own items; the client cannot tick the provider's.
- **Retention dashboard**: one row per live client with rounds used, months with extra rounds and the last ticket, flagged as *notice given*, *live but no retainer*, *often over (suggest an upgrade)*, *low usage (get in touch)* or *healthy*, plus the total monthly fees in force.
- **AI triage**: failing UAT comments are summarised and classified as *bug*, *change request* or *unclear*, with a prompt to raise a change request when scope is creeping.
- **Client logins**: from a client's page the developer opens a login, resets a password or removes a login. The password is generated, shown once with a ready-to-send message, and never stored in the flash, the logs or the browser cache. Anyone signed in can change their own password, which signs out their other devices.
- **Interface**: a small design system on Tailwind v4 (semantic colour tokens in the Sitesquirrels palette of ink navy, amber and paper, component classes, Lucide icons, and a line-drawn squirrel mascot that keeps watch over the server on the sign-in, empty and error pages) with a sidebar back office for desktop and a phone-first client portal. A custom form builder gives every field a label, an inline error and `aria-invalid`, and the monthly report and sign-off certificate print cleanly to A4.

## Architecture

```mermaid
flowchart TB
  subgraph Browser
    direction LR
    C[Client portal<br/>Stimulus + Turbo]
    A[Admin back office]
  end
  subgraph Rails["Rails 8.1 app"]
    CT[Controllers<br/>role and client scoping]
    SS[SealService]
    M[Models<br/>UAT and ticket rules]
    AI[AiSummaryService]
  end
  subgraph Outside["Outside the Rails process"]
    direction LR
    R[[uat-seal<br/>Rust binary]]
    PG[(PostgreSQL<br/>records + digest chain)]
    AS[(Active Storage<br/>screenshots)]
    O[(OpenAI API)]
  end

  C --> CT
  A --> CT
  CT --> M
  CT --> AI
  M --> SS
  SS <-- "canonical JSON in,<br/>digest or verify result out" --> R
  M --> PG
  M --> AS
  AI -- "failing comments only" --> O
```

Rails owns everything except the integrity-critical step. The Rust binary does two things only: `seal` computes a digest and `verify` walks the whole chain.

## How the hash chain works

Each sign-off stores its frozen payload, its own digest and the digest of the sign-off before it:

```
digest(n) = SHA-256( digest(n-1) + "\n" + canonical_json(payload n) )
digest(0) uses the literal "GENESIS"
```

```mermaid
sequenceDiagram
  participant Client
  participant Rails
  participant DB as PostgreSQL
  participant Rust as uat-seal
  Client->>Rails: Sign off round 2 (full name + confirmation)
  Rails->>DB: LOCK TABLE sign_offs, lock the round
  Rails->>Rails: check every result passed
  Rails->>DB: read the latest digest
  Rails->>Rust: seal(prev digest), canonical JSON on stdin
  Rust-->>Rails: new digest
  Rails->>DB: insert read-only sign-off, close round, move project to Launch
  Rails-->>Client: certificate UAT-CLIENT-001
```

Payloads are canonicalised (keys sorted recursively) so the same content always produces the same digest. The table lock stops two sign-offs racing for the same previous digest.

`uat-seal verify` reads `digest<TAB>prev_digest<TAB>payload` lines in order and catches:

| Tampering | Detected as |
| --- | --- |
| Editing a stored payload (for example changing a result or the signer) | `digest_mismatch` at that record |
| Deleting a sign-off | `prev_mismatch` at the next record |
| Re-ordering sign-offs | `prev_mismatch` |
| Editing a payload and recomputing its digest to hide it | `prev_mismatch` at the next record |
| Malformed rows | `format_error` |

### Why Rust for this part

The seal is the one piece whose correctness the whole sign-off depends on, so I kept it small, pure and separately testable: about 230 lines with 10 unit tests, no I/O beyond stdin and stdout, and no dependency on the Rails runtime. Shipping it as a standalone binary also means the chain can be verified from an export without running the app. The Rails side calls it through `Open3`; moving to a native extension (magnus / rb-sys) would be a drop-in change behind `SealService`.

## Security decisions

- **Access control**: admin routes require the admin role; every client query is scoped to the client's own company, and other clients' records return 404 rather than 403.
- **Only the client can sign**: the admin cannot sign on a client's behalf. Signed rounds and their results cannot be edited.
- **No demo accounts in production**: production seeds create nothing unless `ADMIN_EMAIL` and `ADMIN_PASSWORD` are set. This was caught while testing a production boot, where the first version would have created a demo admin with a known password.
- **Untrusted model output**: AI results are only accepted for test case codes that exist and categories on an allow-list; anything else is dropped. Client comments are sent as data, and the prompt tells the model not to follow instructions inside them.
- **Uploads**: screenshots must be images and at most 10 MB each. Signed sign-off files must be PDF, PNG or JPEG (never SVG or HTML) and are served through a controller that checks the client first, with `Cache-Control: no-store`, instead of a public blob URL.
- **Links shown to clients**: system info URLs must be `http://` or `https://`, so a `javascript:` link cannot reach the portal, and they open with `rel="noopener noreferrer"`.
- **Scanning**: Brakeman reports 0 warnings, bundler-audit and importmap audit report no known vulnerabilities, and all three run in CI.

## Tests

```bash
bin/rails test           # 78 tests: models, services, full UAT, maintenance and retainer journeys
cd seal && cargo test    # 10 tests: sealing and every tampering case above
```

The integration tests walk the real flows end to end: a client fails a test with a screenshot, the round is resubmitted, the client signs off, the admin verifies the chain, and a direct database edit is then reported as broken. The Rails tests call the real Rust binary.

CI (GitHub Actions) runs `cargo fmt`, `cargo clippy -D warnings`, `cargo test`, RuboCop, Brakeman, the dependency audits and the Rails suite against PostgreSQL.

## Running locally

```bash
brew install postgresql@16 && brew services start postgresql@16
# Ruby 3.3+ and Rust (rustup) required
bundle install
bin/build-seal          # builds the Rust binary into bin/uat-seal (rerun on a new machine)
bin/rails db:setup      # creates the database and demo data (sign-in details are in db/seeds.rb)
bin/dev                 # http://localhost:3000
```

To check the interface by eye, add demo data for every state (a failed round with a screenshot, a pending CR, a sign-off, a retainer under notice) and take screenshots of 32 pages at phone and desktop widths:

```bash
bin/rails db:seed:replant dev:ui_states
bin/rails runner script/ui_pages.rb > tmp/ui_pages.json
node script/ui_snapshots.mjs tmp/ui_pages.json tmp/ui/latest   # needs Playwright and a running server
```

Optional AI triage:

```bash
export OPENAI_API_KEY=sk-...
export OPENAI_MODEL=gpt-4o-mini   # any chat model that supports JSON output
```

## Deployment

Running on **Render's free tier** (Docker, Frankfurt) with **Neon's free Postgres** (Frankfurt), at no cost.

- The `Dockerfile` builds and tests `uat-seal` in a Rust stage, then copies the binary into the Rails image. The container listens on `$PORT` as a non-root user.
- Free Render instances have no persistent disk, so screenshots are stored in Postgres via [active_storage_db](https://github.com/blocknotes/active_storage_db).
- Each boot runs `db:prepare`, then an idempotent seed that creates the admin from `ADMIN_EMAIL` / `ADMIN_PASSWORD`. No demo data is created in production.
- Environment: `DATABASE_URL` (Neon direct connection, not the pooler, so migrations work), `RAILS_MASTER_KEY`, `ADMIN_EMAIL`, `ADMIN_PASSWORD`, `WEB_CONCURRENCY=0` (single Puma process for 512 MB), and optionally `OPENAI_API_KEY`. Email notifications need `SMTP_ADDRESS`, `SMTP_PORT`, `SMTP_USERNAME` and `SMTP_PASSWORD` (for Gmail: `smtp.gmail.com`, `587`, the address and an App password), plus optional `MAIL_FROM` and `APP_HOST`; without them nothing is sent and the rest works.
- `render.yaml` describes the same setup as a Blueprint. Pushing to `main` redeploys automatically.
- Render puts a free service to sleep after about 15 minutes without traffic, and waking it takes close to a minute. A small Cloudflare Worker in [`ops/keepalive`](ops/keepalive) requests `/up` every 10 minutes so that doesn't happen. That uses about 744 of the workspace's 750 free hours a month, so it only works while this is the workspace's only free web service.

## Limitations and next steps

- **The chain proves integrity, not identity.** Someone with full database access could rebuild the entire chain from scratch. The next step is to anchor the latest digest outside the system: email it to the client at each sign-off, or use an RFC 3161 timestamping service.
- **Not a legal e-signature.** Contract terms (for example "no reply within 5 working days counts as acceptance") still belong in the signed contract.
- **Interface language**: Cantonese only for now; adding English through Rails i18n is straightforward.
- **AI triage is advisory.** It suggests, the developer decides.

## How it was built

Built over four short iterations, using Claude (Anthropic) as an AI pair programmer for implementation, with each iteration checked by automated tests and a scripted browser walkthrough before moving on. Several bugs were caught that way, including the production demo-account issue above and a time total that counted an unsaved form entry.
