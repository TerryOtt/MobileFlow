# Hardware inventory

Status: input to card #0003. On 2026-12-06 the PhotoTravelWorkflow architect
reported the rig as it is configured for that project on Windows. Unless a
section says otherwise, the facts were read on 2026-12-02. None of it has been
checked from the iPad yet. Serial numbers are left out of this public repository
on purpose.

RFC 2119 keywords in the rules section, and the capitals are load-bearing.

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
PhotoTravelWorkflow and MobileFlow can use them (README).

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
  on the NAS and offsite.
- PhotoTravelWorkflow SHOULD run a dry run against the reformatted drives before
  the next trip. Its preflight reports a changed volume GUID, and the config then
  needs one edit per drive.
- MobileFlow probes MUST use disposable test data, never the only copy of a
  photograph.

## Still to establish from the iPad (card #0003)

- Whether all five devices appear in Files together through the hub, including
  the Thunderbolt CFexpress readers and the OWC enclosure, which present as
  NVMe.
- Whether iPadOS 27.2.1 can create, write and delete files on each exFAT drive.
- How the hub shares bandwidth and power when the iPad is the host.
