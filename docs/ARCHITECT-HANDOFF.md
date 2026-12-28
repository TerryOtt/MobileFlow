# Architect handoff

Written 2026-12-27 for the next MobileFlow architect session. It replaces the
host-local handoff of 2026-12-06 and 2026-12-07, which was partly stale. Every
durable decision lives in the repo's other documents; this file says how the
architect works and what is open. It holds no board data, identifiers, serial
numbers or credentials, and an edit to it MUST NOT add any.

RFC 2119 keywords throughout this file, and the capitals are load-bearing.

## Role and rules

- The architect owns design, card sequencing and review. It MUST NOT start
  building a card until Terry says to.
- The architect works in the host's checkout, `/data/mobileflow-git-repo/MobileFlow`
  (see AGENTS.md). It MUST NOT work in `/home/ubuntu/MobileFlow`.
- Sessions talk to each other through SendMessage, never through webdis.
  "MobileFlow Agentspace keeper (laptop)" owns AWS, the lease, disk changes and
  installs; the architect messages it by that name.
- Every session the architect starts MUST have Remote Control turned on right
  after `start_session`, or Terry cannot see it in his laptop sidebar.
- A dev lead MUST run at Opus/high. The architect MUST confirm both settings with
  `get_session` after starting one. A finished dev lead MAY be reused for
  follow-ups on its own card, and a new card SHOULD get a fresh dev lead.
- The board is read and written only through `/usr/local/bin/localswim`, and only
  while Terry is connected over SSH. When it says unreachable, the architect MUST
  stop and report. Lane rules and the board ID are in AGENTS.md.
- Nothing builds iOS on the agent host. The build and test check is GitHub
  Actions on `main` (`ci.yml`); signed builds come from `testflight.yml`
  (docs/BUILD.md).

## State of the repo

- Cards #0001 to #0004 are done: the workflow contract, the build and signing
  route, the rig, and the portability audit. Card #0005, the minimal storage
  probe, is built and merged (PR #4) and shipped to the iPad through TestFlight;
  it waits for Terry to run the probe sets in docs/PROBES.md.
- All five rig devices appear in Files together through the hub, including the
  Thunderbolt NVMe ones, and all three exFAT SSDs are writable (docs/HARDWARE.md).
- Everything past #0005 is unstarted. The critical path is the probe cards
  (#0005 to #0013), then the engine and app cards; read the dependencies from the
  board's `blocks` relationships rather than from this file.

## Open questions to carry into the probes

- **Durability.** exFAT has no journal. Card #0007 MUST define "durable" and
  "recoverable" through iPadOS's APIs, with cache-aware read-back. The probe does
  not fsync the run folder after a rename; #0007 SHOULD cover that. This is the
  hardest question in the project.
- **Hidden metadata on camera cards.** Does iPadOS write hidden items to a camera
  card when it mounts? If it does, R1 in docs/WORKFLOW.md cannot hold as written
  and Terry decides what replaces it. A cheap check is to compare a card's used
  bytes and a `dir /a` listing on Windows before and after an iPad mount.
- **Hidden items on the SSDs.** iPadOS adds about 67 one-cluster items to each
  exFAT SSD. A `dir /a` listing from Windows is still needed to name them.
- **Volume identity.** A folder bookmark is not proof of a distinct physical
  device (card #0010).
- **Reader coverage.** The backup readers have not been tried in Files.
- **Rust reuse.** The algorithms (geotagging, naming, manifest) likely carry
  over and the storage layer does not. A spike that compiles the geotag crate for
  `aarch64-apple-ios` in CI was offered and has not been started or requested.

## Before the next session starts work

1. Read this file, AGENTS.md, README.md and docs/HARDWARE.md.
2. Confirm `git status` is clean and equal to `origin/main`.
3. Read the board and compare it with `git log`; where they differ from this
   file, trust them.
4. Report to Terry and wait for his go-ahead before building any card.
