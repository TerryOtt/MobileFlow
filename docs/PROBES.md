# Storage probes

Status: card #0005. The probe described here is built and unit-tested in CI;
it has not yet run on the iPad. Results below are empty until Terry runs it on
the rig.

RFC 2119 keywords in the rules and procedure sections, and the capitals are
load-bearing.

## What the probe is

A disposable SwiftUI app, built from `App/` and installed through TestFlight
(`docs/BUILD.md`). It is a proof of concept for card #0005, not the offload
engine: it copies a few fixture files from one picked folder to another and
records how long each step takes. Later cards build on its measurements:
folder permissions (#0006), durable writes and cache-aware read-back (#0007),
throughput (#0009) and device identity (#0010).

It does five things:

1. **Pick two folders.** The system folder picker chooses one source folder
   and one destination folder. The app holds each folder's security scope only
   while it reads identity, lists files or runs a copy, and saves a bookmark
   in its own settings so a relaunch reopens the folder without asking.
2. **Show each folder's identity as iPadOS reports it:** folder name and path,
   volume name, volume UUID and identifier, format, file-system type, capacity,
   free space, mount point, mount source, file-system ID and block size. A value
   iPadOS doesn't report shows as "Not reported".
3. **List the source folder's files** (regular, non-hidden files, at most
   5,000), and let Terry tick the ones to copy.
4. **Copy each ticked file** into a new run folder on the destination,
   hashing as it goes, then flush it, give it its final name, read it back and
   hash it again.
5. **Keep a JSON record of each run** on the iPad (the newest 20), and share
   any of them from the share sheet.

### What one file goes through

| Step | Call | Recorded as |
| --- | --- | --- |
| Open the source | `open(O_RDONLY \| O_NOFOLLOW)`; with the cache toggle on, `fcntl(F_NOCACHE)` | `sourceStatBefore` (size, modified, accessed) |
| Create the destination | `open(O_WRONLY \| O_CREAT \| O_EXCL \| O_NOFOLLOW)` on `NNN-<name>.mobileflow-partial` | |
| Stream | One buffer of the chosen size: `read`, SHA-256 update (CryptoKit), `write`, until the end | `sourceRead`, `sourceHash`, `sourceReadAndHash`, `write`, `sourceSHA256` |
| Recheck the source | `stat` after the source is closed | `sourceStatAfter`, `sourceMetadataChanged` |
| Flush | `fsync`, then `fcntl(F_FULLFSYNC)`, timed separately | `fsync`, `fullFsync`, each with `ok` or the error |
| Final name | `renamex_np(RENAME_EXCL)`; if the file system refuses the flag, `rename` after `lstat` shows the name is free | `rename` with the method used |
| Read back | `open(O_RDONLY)`, the same buffer, SHA-256 | `readBack`, `readBackSHA256`, `hashesMatch` |

Each timing has seconds and MB/s, where MB is 10^6 bytes. The run also records
the device model (`uname`, such as `iPad17,1`), iPadOS version, app version and
build, buffer size, cache setting, both folders' identities, and the free space
on both volumes before the first file and after the last.

### What it does not claim

- **A matching read-back is not verification on the media.** The read-back
  can be served from the iPadOS cache, and the SSD has a cache of its own.
  F_NOCACHE asks iPadOS not to cache the reads; it isn't a guarantee. Every
  run and every file says so, and the app's wording is **Copied and
  hash-checked**, the prototype wording `docs/WORKFLOW.md` allows. Cache-aware
  verification is card #0007.
- **The identity values do not identify a physical device.** A label, UUID or
  mount point can repeat or change. Both test cards are `EOS_DIGITAL`
  (`docs/HARDWARE.md`). Physical identity is card #0010.
- **One file at a time, one destination.** It does not measure the three-SSD
  fan-out or the hub's shared bandwidth (cards #0009 and #0011).
- **No lifecycle behavior.** The app keeps the screen awake during a run. What
  happens if a drive is pulled or the app is suspended is card #0008's
  question; screen lock and background running are card #0012's.

## Safety rules

These are the rules the probe's code follows, and the rules for running it.

- The probe MUST NOT write, rename, delete or modify anything under the
  source folder. It opens source files only with `O_RDONLY`.
- The probe MUST NOT write to the source's volume at all. Before a run it
  compares the two folders' statfs file-system IDs and mount points, and it
  refuses when they match, when one folder is inside the other, or when iPadOS
  didn't report enough to tell.
- The probe MUST write only inside `MobileFlow-probe/<run-id>/` on the
  destination. It creates `MobileFlow-probe/` if it is missing, and it refuses
  to run if that name is a file. The run folder MUST be new: an existing one is
  refused, not reused.
- The probe MUST NOT overwrite anything. Files are created with `O_EXCL`, and
  the final name is given with `RENAME_EXCL`.
- The probe deletes nothing, on any drive, including its own files. A
  cancelled or failed file keeps its `.mobileflow-partial` name. Terry removes
  old run folders in Files when he wants the space back. (The app does prune
  its own saved JSON records on the iPad to the newest 20.)
- The probe MUST be run on fixture data only. The two test cards hold copies of
  one NAS day's CR3 and XMP files (`docs/HARDWARE.md`), so they qualify. A card
  that holds the only copy of a photograph MUST NOT be inserted while the probe
  runs.

### A limit the app can't remove

iPadOS wrote about 67 hidden items to every exFAT SSD it mounted on 2026-12-07
(`docs/HARDWARE.md`). If it does the same to a camera card, the card is written
when it is inserted, before the app runs, and no app can stop that. Reading a
file on exFAT can also update its access time. The probe doesn't hide either:
it records each source file's size, modification time and access time before
and after it is read, and the source volume's free space before and after the
run. `sourceMetadataChanged: true` or a change in the source's free space is a
finding against requirement R1, and MUST be reported to the architect.

## How to run it on the rig

### Before the first run

1. Install the build from TestFlight once the architect merges card #0005's
   pull request. The screen MUST read "MobileFlow probe" and show the build
   number. Note the build number.
2. Use the two test cards from card #0003 (each about 16 GB of NAS copies).

### Each run

1. Power the Element 5 Hub from its adapter, connect the iPad to the hub's host
   port, then attach the card reader and the SSD for this run.
2. Open MobileFlow. Tap **Choose source folder…** and pick
   `DCIM/100CANON` on the card (or whichever folder holds the test files). Tap
   **Choose destination folder…** and pick the SSD's top level.
3. Check both identity sections. Note anything that reads "Not reported".
4. Choose the buffer size (4 MiB to start) and leave **Ask iPadOS not to cache
   reads** off for the first run.
5. Tick the files. For timings that compare, use the same files every time:
   one large CR3 and its XMP, then five CR3s.
6. Tap **Copy**. Keep the app in front until the run finishes.
7. Read the **Last run** section. Every file MUST say "Hashes match". Any other
   result, any error, and any warning about the source changing MUST be
   reported, with the JSON.
8. Tap **Share this run's JSON** and save it somewhere private (it holds volume
   UUIDs). Send it to the architect, or give the architect the numbers below.

### The first set of runs

Card #0005's acceptance asks for reproducible timings, so each line below is
run at least twice, back to back, with the same files:

| Run | Source | Destination | Buffer | Read cache |
| --- | --- | --- | --- | --- |
| A | CFexpress card (Angelbird reader) | `OWC` | 4 MiB | Default |
| B | CFexpress card | `OWC` | 4 MiB | F_NOCACHE |
| C | SD card (UGreen reader) | `SanDisk` | 4 MiB | Default |
| D | SD card | `MyPassport` | 4 MiB | Default |
| E | CFexpress card | `OWC` | 256 KiB, then 16 MiB | Default |

The second run of a pair reads source files the iPad has just read, so its
source timings MAY come from the cache. That difference is a result, not an
error: record both runs.

## Recording results

Results go in the table below. Serial numbers, volume UUIDs, volume
identifiers and file-system IDs MUST NOT be recorded in this public repository;
the JSON keeps them for private use. Record whether each was reported, not its
value. Paths MAY be recorded: they show where iPadOS mounts external drives,
and they hold no serial.

The JSON files themselves MUST NOT be committed unless the architect strips
those fields first.

## Results

None yet.

| Date | Build | Run | Source → destination | Buffer, cache | Files, bytes | Read+hash MB/s | Write MB/s | fsync s | F_FULLFSYNC s | Read-back MB/s | Hashes match | Source changed |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |

### Identity as iPadOS reported it

| Date | Folder | Volume name | Format / type | UUID reported | Identifier reported | Mount point | Removable / ejectable / internal |
| --- | --- | --- | --- | --- | --- | --- | --- |
