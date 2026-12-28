# Architect handoff

Status: written 2026-12-27, when the architect session moved to the agent
host's data disk (AGENTS.md, Agent host). It replaces a handoff file the
previous architect kept outside the repository on 2026-12-06 and 2026-12-07.
Where this file and the board or `git log` disagree, the board and `git log`
are right, and this file SHOULD be corrected.

RFC 2119 keywords in this file, and the capitals are load-bearing.

This file MUST NOT hold tokens, account names, IDs (lease, session, team,
board, lane or card-system IDs), user names, drive serials or volume serials,
or board data such as lane states and comments. AGENTS.md gives the board ID;
the board holds card state.

## Roles

- **The architect owns design, card sequencing and review.** It MUST NOT start
  building a card, or start a dev lead on one, until Terry says to.
- **A dev lead builds one card** on its own branch and opens a pull request;
  the architect reviews and merges it. A dev lead MUST run at Opus/high, and
  the architect MUST confirm both with `get_session` after starting it. A dev
  lead that built a card SHOULD be reused for that card's follow-ups, since it
  has the context; a new card SHOULD get a fresh dev lead.
- **Remote Control SHOULD be turned on for every session the architect
  starts,** right after `start_session`, or Terry can't see it from his
  laptop. If the app refuses, the architect MUST ask Terry to turn it on.
- **agentspace's keeper, a session on Terry's laptop, owns AWS, the host's
  lease, its disks and installs.** Lease renewals and disk changes go through
  it. A disk size change MUST have Terry's word on the size first.
- **PhotoTravelWorkflow's architect knows the upstream Windows tool and the
  rig,** and reads drives back on the XPS 15 when a check needs Windows.
- **Sessions MUST talk to each other only through cross-session messaging**
  (`SendMessage`), never a webdis queue.

## Working on the agent host

- The host is linux/arm64. **Nothing builds or tests the iPad app on it.**
  GitHub Actions is the build and test check: `ci.yml` on every push to main
  and every pull request, `testflight.yml` on a push to main that touches the
  app, its tests, `project.yml`, `ci/`, `scripts/ci/` or the workflow itself.
  A documentation-only push MUST NOT be expected to produce a TestFlight
  build. `docs/BUILD.md` has the rest.
- An internal TestFlight build expires 90 days after upload. The #0005 probe
  build was uploaded on 2026-12-07, so it lapses in early March 2027 unless a
  newer build replaces it.
- The board is reached through `/usr/local/bin/localswim` (AGENTS.md). It
  answers only while Terry is connected over SSH. When it reports the board
  unreachable, the architect MUST stop and report.

## Where the work stands, 2026-12-27

From the repository; the board is authoritative for each card's lane.

- **#0001, #0002, #0003 and #0004 have their evidence in the repository:**
  `docs/WORKFLOW.md`, `docs/BUILD.md`, `docs/HARDWARE.md` and
  `docs/PORTABILITY-AUDIT.md`. The build route from GitHub Actions through
  TestFlight to the iPad was proven on 2026-12-06. The three travel SSDs were
  reformatted exFAT on 2026-12-07, and all five devices appear in Files
  through the hub.
- **#0005, the minimal storage probe, is built.** PR #4 merged on 2026-12-07,
  and its TestFlight upload succeeded the same day (app version 0.2.0). Its
  results table in `docs/PROBES.md` is empty: the probe has not yet been run
  on the rig.
- **Next step, which is Terry's:** run probe sets A to E in `docs/PROBES.md`,
  each at least twice, and send the run JSON or its numbers. The architect
  then records the results in `docs/PROBES.md`, with no UUIDs, identifiers or
  serials, and moves #0005 to Ready for review.
- **Order after #0005** comes from the board's `blocks` relationships
  (`localswim relationship list`). On 2026-12-07 the path ran #0005, then
  #0006 (folder permissions), then #0007 (durable writes and read-back), which
  most later probes and the architecture card (#0013) depend on.

## Open questions to carry

- **Does iPadOS write hidden metadata to a camera card when it mounts one?**
  If it does, requirement R1 in `docs/WORKFLOW.md` can't hold on the iPad as
  written, and the remedy is Terry's decision. A cheap check: on Windows,
  record a test card's used bytes and a hidden-files listing, mount the card
  on the iPad, then compare. Terry deferred it on 2026-12-07.
- **Which hidden items iPadOS writes to each SSD** (about 67 per drive,
  `docs/HARDWARE.md`): a hidden-files listing from Windows is still to be
  taken.
- **PhotoTravelWorkflow's read-back of `OWC` and `SanDisk`** after the
  reformat is still to be done (`docs/HARDWARE.md`, rules section).
- **The backup readers** (ProGrade CFexpress, SanDisk and Lexar SD) have not
  been tried in Files; only the primary readers were (`docs/HARDWARE.md`).
- **For #0007: the probe does not fsync the run folder after a rename.** #0007
  MUST decide whether directory entries need their own flush.
- **Rust reuse.** PhotoTravelWorkflow's algorithms (geotagging of CR3, GPX
  and XMP; naming; the manifest) look reusable; its storage layer does not.
  The architect offered a spike that compiles the geotag crate for
  `aarch64-apple-ios` in CI. Terry has not asked for it, and it MUST NOT start
  without his word.

## Risks the probes have to answer

- **exFAT has no journal.** #0007 has to define "durable" and "recoverable"
  without one, through iPadOS's APIs, with cache-aware read-back. This is the
  hardest question in the project.
- **Files has no Eject for an external drive** (`docs/HARDWARE.md`). The app
  MUST make its writes durable itself before it tells Terry a drive is safe to
  unplug.
- **Physical identity of the three SSDs and two cards (#0010).** A folder
  bookmark, label or volume UUID is not proof of a distinct device; both cards
  are labeled `EOS_DIGITAL`.
- Retired on 2026-12-07: the risk that iPadOS hides PCIe-tunneled NVMe devices.
  The OWC enclosure and the Angelbird CFexpress reader both appear in Files.

## When a new architect session starts

1. It MUST read this file, AGENTS.md, README.md and `docs/HARDWARE.md`.
2. It MUST confirm that `git status` is clean and equal to `origin/main`.
3. It MUST read the board and compare it with `git log`. Where either differs
   from this file, it MUST trust them and SHOULD correct this file.
4. It MUST report to Terry and wait for his go-ahead before building any card.
5. Only one architect session SHOULD work in the checkout at a time. Two
   architects writing to the same folder overwrite each other's work.
