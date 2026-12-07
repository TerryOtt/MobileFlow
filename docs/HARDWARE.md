# Hardware inventory

Status: input to card #0003. On 2026-12-06 the PhotoTravelWorkflow architect
reported the rig as it is configured for that project on Windows. Unless a
section says otherwise, the facts were read on 2026-12-02. None of it has been
checked from the iPad yet. Serial numbers are left out of this public repository
on purpose.

RFC 2119 keywords in the rules and checks sections, and the capitals are
load-bearing.

## iPad

| Item | Detail |
| --- | --- |
| Tablet | 11-inch iPad Pro M5, 1 TB, in a black Smart Folio. In hand on 2026-12-06 |
| OS | iPadOS 27.2.1 (2026-12-06) |

## Hub

| Item | Detail |
| --- | --- |
| CalDigit Element 5 Hub | Thunderbolt firmware 71.71. Its USB PD firmware can't be read from Windows |

## Travel SSDs (the three photo destinations)

Each is 3726 GiB (4 TB). All three were NTFS after a quick format on 2026-12-02.
On 2026-12-06 Terry decided to reformat them as exFAT, so that both
PhotoTravelWorkflow and MobileFlow can use them (README). Terry reformatted
them on the XPS 15 on 2026-12-07, one at a time: exFAT, quick format, the
Windows default allocation unit, which is 1 MiB on these drives. `chkdsk`
found no problems on any of them. The 1 MiB cluster costs up to 1 MiB per
small file such as an XMP sidecar, which is small beside a 4 TB drive.

| Drive | Link | Label | Firmware |
| --- | --- | --- | --- |
| OWC Express 1M2 enclosure with a WD_BLACK SN850X 4000 GB | Thunderbolt, enumerated as NVMe through the hub's Thunderbolt 5 port on 2026-12-02 | `WD Black SN850X` | Enclosure 42.29 (OWC lists none newer); SN850X current on 2026-11-28 |
| SanDisk Extreme Pro V2 4 TB | USB 3.2 Gen 2x2 | `External SanDisk 4TB` | 1087 |
| WD My Passport SSD 4 TB | USB 3.2 Gen 2 (10 Gbps) | `WD My Passport 4TB` | 2067 |

## Card readers

| Reader | Role | Link | Firmware or revision |
| --- | --- | --- | --- |
| Angelbird Performance CFexpress | Primary CF | — | 3b.4 |
| ProGrade PG04 CFexpress | Backup CF; discontinued | Thunderbolt 3 | 20.0 |
| UGreen SD (Genesys GL3224-class) | Primary SD | USB | Revision 2957 |
| SanDisk SDDR-409 SD | Backup SD | USB | MA03 |
| Lexar LRW450U SD/microSD | Backup SD | USB | Revision 0009 |

## Camera and cards

| Item | Detail |
| --- | --- |
| Camera | Canon EOS R5, firmware 2.2.1. Files are named `DCIM\100CANON\_DOO####.CR3` |
| Primary CF card | Angelbird AV PRO SE CFexpress Type B 512 GB, firmware AVX2.30 |
| Card case | 3 × 512 GB CFexpress Type B and 3 × 512 GB SDXC UHS-II |

## Rules for reformatting and testing

- The travel SSDs MUST be formatted one at a time. Several formats running at
  once preceded a Windows storport bugcheck on 2026-12-02.
- A travel SSD MUST NOT be formatted until the last trip's copies are confirmed
  on the NAS and offsite. Terry confirmed this for all three drives on
  2026-12-06.
- An exFAT volume label holds at most 11 characters, so none of the three NTFS
  labels survives the reformat (`WD Black SN850X` is 15, `External SanDisk 4TB`
  20, `WD My Passport 4TB` 18). Each drive MUST get a new label of 11 characters
  or fewer, chosen by Terry, and the three labels MUST differ. A label is a
  name for people; it is not proof of which physical drive is attached. Terry
  chose `OWC`, `SanDisk` and `MyPassport` on 2026-12-06 (Results table).
- PhotoTravelWorkflow SHOULD run a dry run against the reformatted drives before
  the next trip. PhotoTravelWorkflow finds each destination by disk serial,
  with the volume GUID as a local index, and never reads the Windows volume
  label, so the new labels change nothing for it. The quick format kept the
  `MyPassport` drive's volume GUID, so it needed no config edit (checked by
  the PhotoTravelWorkflow architect on 2026-12-07, its commit 1101c1c). `OWC`
  and `SanDisk` are still to be read back there.
- MobileFlow probes MUST use disposable test data, never the only copy of a
  photograph.

## Still to establish from the iPad (card #0003)

- Whether all five devices appear in Files together through the hub, including
  the Thunderbolt CFexpress readers and the OWC enclosure, which present as
  NVMe.
- Whether iPadOS 27.2.1 can create, write and delete files on each exFAT drive.
- How the hub shares bandwidth and power when the iPad is the host.

## Checks for card #0003

Terry runs these on the rig; Bot records the results below. Serial numbers MUST
NOT be recorded here.

1. **Reformat on the XPS 15, one drive at a time.** For each drive: attach it
   alone, confirm by model and size in Disk Management that the drive letter is
   that drive, then quick-format it as exFAT with the default allocation unit
   and its new label. The next drive MUST NOT be attached until the format
   finishes. Record the label, file system, capacity and free space.
2. **Prepare throwaway cards.** Take a spare 512 GB CFexpress and a spare SDXC
   from the case, and shoot a few dozen R5 frames to both slots. These frames
   MUST be fresh test shots, never the only copy of a photograph.
3. **Each SSD alone, plugged straight into the iPad.** In Files: the drive
   appears under its label; create a folder, copy a file into it, then delete
   both. Record pass or fail and any error text.
4. **All five devices through the hub at once.** Power the hub from its
   adapter, connect the iPad to the hub's host port, then attach the Angelbird
   CFexpress reader, the UGreen SD reader and the three SSDs. Take a screenshot
   of the Files sidebar. Record which device is on which port, and the adapter.
5. **Eject and reinsert.** In Files, eject the SD card and then reinsert it
   without unplugging the reader. Record whether the UGreen reader comes back
   (on Windows it drops off). Repeat with the Angelbird reader.
6. **Read the cards.** On both cards, confirm Files shows
   `DCIM/100CANON/_DOO####.CR3` and the frames shot in step 2.
7. **If a device is missing in step 4,** retry it alone, straight into the
   iPad, and record whether it appears there. That separates an iPadOS limit
   from a hub limit.

### Results

| Device | Label (exFAT) | File system | Free space | Alone: seen | Alone: write/delete | Hub: seen | Hub port |
| --- | --- | --- | --- | --- | --- | --- | --- |
| OWC Express 1M2 + SN850X | `OWC` | exFAT, 1 MiB clusters | 4,000,745,259,008 bytes (3.63 TB) | Yes | Pass | — | — |
| SanDisk Extreme Pro V2 4 TB | `SanDisk` | exFAT, 1 MiB clusters | 4,000,727,433,216 bytes (3.63 TB) | — | — | — | — |
| WD My Passport SSD 4 TB | `MyPassport` | exFAT, 1 MiB clusters | 4,000,727,433,216 bytes (3.63 TB) | — | — | — | — |
| Angelbird CFexpress reader | n/a | — | n/a | — | n/a | — | — |
| UGreen SD reader | n/a | — | n/a | — | n/a | — | — |

Hub power adapter: —. Eject and reinsert: —.

### Findings on the iPad

Observed by Terry on iPadOS 27.2.1, 2026-12-07.

- **The Thunderbolt NVMe enclosure appears in Files.** `OWC`, plugged straight
  into the iPad, showed under Locations, and Files created a folder, pasted a
  file into it and deleted both. Get Info reported the format as ExFAT. This
  retires the risk that iPadOS hides a PCIe-tunneled SSD, for one drive
  attached alone; the five-device check through the hub is still open.
- **Files has no Eject for an external drive.** Its menu offers Open in New
  Window, Rename, Erase and Get Info. The user unplugs the drive when it is
  idle, so card #0007 MUST NOT rely on an eject to flush the drive's cache:
  the app has to make its writes durable itself before it says a drive is safe
  to unplug.
- **Something wrote about 70 MB to `OWC` on the iPad.** Windows reported 6 MiB
  used after the format; after the iPad's write test, with the test folder
  deleted, Get Info reported 76,546,048 bytes used. The likely cause is
  metadata Apple systems leave on external volumes (for example `.Spotlight-V100`,
  `.fseventsd`, `.Trashes`); a hidden-files listing from Windows is still to
  be taken. If confirmed, PhotoTravelWorkflow and MobileFlow MUST treat those
  entries as expected rather than as unknown files on a destination.
- Get Info shows the volume's created and modified dates as the Unix epoch,
  because exFAT stores no volume creation date.
