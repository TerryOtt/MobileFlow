# Builds, signing and iPad installation

Status: card #0002. The route below was proven end to end on 2026-12-06: CI
cloud-signed and uploaded build 0.1.0 (2.1), and Terry installed it from
TestFlight on the iPad and saw it launch. "Proven" below covers what that run
showed, and nothing more.

## Evidence, 2026-12-06

| Check | Result |
| --- | --- |
| Unsigned check | `ci.yml` passed on the `xcode-27` image 20261123.0387.2 (macOS 27.0.1), Xcode 27.2 (27B52): tests on the iPad Pro 11-inch (M5) simulator, iOS 27.2, and a Release build for `generic/platform=iOS` ([run 47683598786](https://github.com/TerryOtt/MobileFlow/actions/runs/47683598786)) |
| Signed build | `testflight.yml`, dispatched by Terry on `main` at 70c16d5, passed every step. An unsigned archive was cloud-signed at export; `xcodebuild` logged "Upload succeeded" and "Export Succeeded" for build 0.1.0 (2.1) at 7:39pm EST ([run 47723088147](https://github.com/TerryOtt/MobileFlow/actions/runs/47723088147)) |
| App Store Connect | Build 0.1.0 (2.1) reached the internal group `Terry` as "Testing, expires in 90 days", with no "Missing Compliance" stop |
| iPad | Terry accepted the TestFlight invitation, installed the build on the 11-inch iPad Pro M5 (iPadOS 27.2.1), and the app launched showing "Hello from MobileFlow" |

RFC 2119 keywords in the rules sections, and the capitals are load-bearing.

The route was proven with a placeholder app that showed "Hello from
MobileFlow" and its version and build number. Card #0005 replaced it with the
storage probe (`docs/PROBES.md`), which copies fixture files between two picked
folders. Neither is the offload engine. The probe needs no entitlement: it
reaches folders through the system picker's security-scoped URLs.

## Two trust levels

| | Unsigned check | Signed build |
| --- | --- | --- |
| Workflow | `.github/workflows/ci.yml` | `.github/workflows/testflight.yml` |
| Runs on | Push to `main`, every pull request (forks included), manual dispatch | Push to `main` that touches the app, or manual dispatch on `main` |
| Secrets | None | `testflight` environment only |
| Produces | Test results and a compile for iPadOS devices; nothing leaves the runner | A cloud-signed build uploaded to TestFlight |
| What a pass means | The code compiles with Xcode 27.2 and its tests pass on the iPad Pro 11-inch (M5) simulator | The build is signed by Terry's team and on its way to his iPad |

Rules:

- `ci.yml` MUST NOT read secrets, sign or upload. Fork pull requests run it, and
  GitHub withholds secrets (except `GITHUB_TOKEN`) from workflows that forks
  trigger.
- An upload MUST be deliberate. `testflight.yml` starts on a push to `main`
  only when the push changes `App/`, `AppTests/`, `project.yml`, `ci/`,
  `scripts/ci/` or the workflow itself, and otherwise only by manual dispatch.
  A doc-only push to `main` MUST NOT upload a build, so new paths that change
  the shipped app MUST be added to that filter.
- `testflight.yml` MUST NOT gain a `pull_request` or `pull_request_target`
  trigger. Its job also checks `github.ref == 'refs/heads/main'` and the
  repository name, so a dispatch on another branch, or a fork's copy of the
  workflow, does nothing.
- Signing material MUST live only in the `testflight` environment's secrets.
  That environment admits deployments from `main` only, so a job on any other
  branch cannot read them. It MUST NOT be stored in files, committed, or passed
  through chat.
- Third-party actions MUST be pinned to a full commit SHA. `actions/checkout` is
  pinned to v7.0.1 (`3d3c42e5aac5ba805825da76410c181273ba90b1`), and checkout
  does not keep the token (`persist-credentials: false`).

## Runner, Xcode and toolchain

Checked on 2026-12-06 against the runner-images repository, GitHub's docs and
Apple's Xcode support page.

| Choice | Value | Evidence |
| --- | --- | --- |
| Runner label | `xcode-27` | Standard GitHub-hosted runner, macOS 27 on Apple silicon: 3 CPUs (M1), 7 GB RAM, 14 GB SSD. Promoted from preview to GA (runner-images issue 15397, 2026-11-23; GitHub changelog 2026-10-15) |
| Xcode | 27.2 (27B52), selected by path `/Applications/Xcode_27.2.app` | The image has 27.0, 27.1 (default) and 27.2. Apple lists Xcode 27.2 with the iOS 27.2 SDK, deployment targets iOS 15–27, and on-device support for iOS 17 or later, which covers iPadOS 27.2.1 |
| Deployment target | iPadOS 27.0, iPad only | The target iPad runs 27.2.1 |
| Simulator | iPad Pro 11-inch (M5), iOS 27.2 | Listed on the image |
| Project generation | XcodeGen 2.49.0, from `project.yml` | Not on the image. `scripts/ci/install-xcodegen.sh` downloads the release and checks its SHA-256 before use. The generated `.xcodeproj` is not committed |
| Rust | Not installed yet | The engine decision belongs to card #0013. A Rust toolchain will be added when the app links Rust code |

The runner image follows Xcode patch releases: when 27.2.1 ships, it replaces
27.2 at the same path. A workflow that MUST stay on one exact build SHOULD check
`xcodebuild -version`, which both workflows print.

Apple's upload minimums on 2026-12-06: builds MUST use Xcode 26 or later with
the iOS 26 SDK (since 2026-04-28). From April 2027 they MUST use the iOS 27 SDK
and target iOS 15 or later. Xcode 27.2 meets both.

### Billing

Standard GitHub-hosted runners are free and unlimited in public repositories,
macOS included, and `xcode-27` is a standard runner. The `-xlarge` labels are
larger runners, and GitHub bills those even for public repositories. The
workflows MUST NOT use an `-xlarge` label unless Terry approves the cost. If the
repository ever goes private, macOS minutes cost about ten times Linux minutes
($0.062 against $0.006 a minute in GitHub's table on 2026-12-06).

## Signing route

Terry has no Mac, and no iPad is registered with his developer account. That
rules out development signing, which needs a registered device, and anything
that needs Keychain Access on a Mac. The route is therefore:

1. Archive the app **without signing** (`CODE_SIGNING_ALLOWED=NO`).
2. Export it with `xcodebuild -exportArchive -allowProvisioningUpdates`,
   authenticated by an App Store Connect API key, using the method
   `app-store-connect` and the destination `upload`. Xcode creates the App Store
   provisioning profile, signs with a cloud-managed Apple Distribution
   certificate, and uploads to App Store Connect.
3. The export is marked TestFlight internal testing only
   (`testFlightInternalTestingOnly`). Any wider distribution is a separate
   decision for the architect and Terry.

The build number is `<run number>.<run attempt>` of the TestFlight workflow, so a
re-run uploads a new build number instead of colliding with the last one.

The placeholder declares `ITSAppUsesNonExemptEncryption = NO` in `Info.plist`,
so builds SHOULD NOT stop at "Missing Compliance" in TestFlight. The first
upload will confirm this.

Risks still open:

- **Unsigned archive, signed at export.** Proven for the placeholder by run
  47723088147: it needed no Mac and no registered device. The archive carries no entitlements
  of its own. The placeholder needs none. Before the real app adds a capability
  (an app group, iCloud, background modes), the signed build MUST be checked for
  that entitlement.
- **API key role.** Apple's cloud-managed certificate help names "Account Holder
  or Admin" as the role that manages these certificates. An App Manager key is
  not confirmed to work, and one developer-forum report shows it failing with a
  signing permission error. The key therefore uses **Admin**, the least
  documented role that works. If Apple documents a narrower role later, the key
  SHOULD be replaced with one.
- **Fallbacks, in order.** None was needed for the first upload. If a later
  change stops a `CODE_SIGNING_ALLOWED=NO` archive from being cloud-signed at
  export:
  1. Archive with automatic signing: `xcodebuild archive` with
     `-allowProvisioningUpdates` and the same three authentication-key flags,
     then export as now. This SHOULD be tried first. It signs the archive with
     an Apple Development identity, which Xcode normally provisions only for a
     team with at least one registered device. If it fails for that reason,
     registering the iPad's UDID is a step for Terry before this fallback can
     work.
  2. Manual signing. The Apple Distribution certificate's key pair would be
     generated with OpenSSL on Windows, exported as a `.p12`, and stored with
     an App Store profile as `testflight` environment secrets.
  3. A Mac, local or EC2, as `AGENTS.md` says.

## Apple account access

| What | Who | Why |
| --- | --- | --- |
| Paid Apple Developer Program membership | Terry. A one-year order for $99.00 was accepted on 2026-12-06, after his bank held the first charge as possible fraud. Apple activated it on the evening of 2026-12-06; App Store Connect and Certificates, IDs & Profiles showed at 7:11pm EST | TestFlight and distribution signing |
| Explicit App ID `io.github.terryott.mobileflow` | Terry registers it | The app's permanent identity. The placeholder and the real app share it |
| App Store Connect app record | Terry created it on 2026-12-06 as `MobileFlow Offload`, because `MobileFlow` was taken. The name can change before release; the on-device name stays `MobileFlow` (`CFBundleDisplayName`) | Uploads need a record to land in |
| Team API key, Admin role | Terry generates it | Cloud signing and upload from CI |
| Team ID | Terry reads it | Goes in the `APPLE_TEAM_ID` variable. It is not a secret |

### Bundle ID: Terry's decision, 2026-12-06

Terry approved `io.github.terryott.mobileflow` on 2026-12-06. He owns no domain
for this project and chose the GitHub namespace ("No, use GitHub one"). The
placeholder and the real app share this ID, so there is one App Store Connect
record and one TestFlight history. The test bundle,
`io.github.terryott.mobileflow.tests`, is never signed and MUST NOT be
registered.

A bundle ID is permanent once registered: it can't be renamed or moved to
another app, and the app record built on it can't be fully deleted. The ID in
`project.yml` MUST NOT change after registration.

The app *name* is the one that has to be unique across the App Store, not the
bundle ID. `MobileFlow` may already be taken; step 2 below covers that.

## Terry's one-time setup

Apple and GitHub change their menus now and then. If a label below doesn't
match, look for the nearest equivalent and tell the dev lead so this file gets
fixed.

### 1. Register the bundle ID

1. Go to <https://developer.apple.com/account> and sign in.
2. Under **Certificates, IDs & Profiles**, click **Identifiers**.
3. Click **+** next to the Identifiers heading.
4. Choose **App IDs**, then **Continue**. Choose **App**, then **Continue**.
5. Description: `MobileFlow`. Bundle ID: **Explicit**,
   `io.github.terryott.mobileflow`.
6. Leave every capability unticked. Click **Continue**, then **Register**.

### 2. Create the app record

1. Go to <https://appstoreconnect.apple.com>, then **Apps**.
2. Click **+**, then **New App**.
3. Platforms: **iOS**. Name: `MobileFlow`. App names are unique across the
   whole App Store, so it may be taken. If App Store Connect says so, use
   something like `MobileFlow Offload`; the name of an unreleased app can be
   changed later, the bundle ID can't.
4. Primary language: **English (U.S.)**. Bundle ID: pick
   `io.github.terryott.mobileflow` from the list. SKU: `mobileflow`.
5. User access: **Full Access**. Click **Create**.

### 3. Generate the API key

1. In App Store Connect, open **Users and Access**, then the **Integrations**
   tab, then **App Store Connect API**.
2. The first time, click **Request Access** and accept the terms. Only the
   Account Holder can do this.
3. Under **Team Keys**, click **Generate API Key** (or **+**).
4. Name: `MobileFlow GitHub Actions`. Access: **Admin**. Click **Generate**.
5. On the key list, note the **Issuer ID** (above the table) and the key's
   **Key ID**.
6. Click **Download** on the new key. Apple allows only one download. Save the
   `.p8` file somewhere temporary.

### 4. Find the team ID

1. Go to <https://developer.apple.com/account>, then **Membership details**.
2. Note the **Team ID**, ten characters.

### 5. Enter them in GitHub

The `testflight` environment already exists and admits `main` only.

1. Open <https://github.com/TerryOtt/MobileFlow/settings/environments>, then
   **testflight**.
2. Under **Environment secrets**, click **Add environment secret** three times:
   - `ASC_KEY_ID`: the Key ID.
   - `ASC_ISSUER_ID`: the Issuer ID.
   - `ASC_PRIVATE_KEY`: open the `.p8` file in Notepad and paste all of it,
     including the `-----BEGIN PRIVATE KEY-----` and `-----END PRIVATE KEY-----`
     lines.
3. Under **Environment variables**, click **Add environment variable**:
   `APPLE_TEAM_ID` set to the Team ID.
4. Move the `.p8` file into your password manager, or delete it. It MUST NOT be
   left in Downloads or put in the repository.

### 6. Make yourself an internal tester

1. In App Store Connect, open **Apps**, then **MobileFlow**, then the
   **TestFlight** tab.
2. Next to **Internal Testing**, click **+** and create a group named `Terry`.
3. Add yourself as a tester and turn on automatic distribution, if it's offered.

### 7. Run the signed build and install it

1. Do this only after step 5. Open
   <https://github.com/TerryOtt/MobileFlow/actions/workflows/testflight.yml>,
   click **Run workflow**, keep the branch as `main`, and click **Run workflow**.
   This manual run is the first upload. PR #1 was merged on 2026-12-06 before
   the secrets existed, so the run its merge started (run 47688031905) stopped
   at the secrets check, as designed. Later pushes to `main` that change the
   app start an upload by themselves.
2. Watch the run on that same page. If it stops at "Check that the signing
   secrets are set", the error names each missing secret or variable; fix it
   in step 5 and run the workflow again.
3. When the run is green, wait for App Store Connect to finish processing the
   build. Apple emails when it is ready, usually within half an hour.
4. On the iPad, install **TestFlight** from the App Store and sign in with the
   same Apple Account.
5. Accept the invitation. Either open Apple's "invited you to test" email on
   the iPad and tap **View in TestFlight**, or open that email's link on the
   laptop and enter the code it shows under **Redeem** in TestFlight. Until the
   invitation is accepted, TestFlight shows only **Redeem**.
6. In TestFlight, tap **MobileFlow Offload**, then **Install**, then **Open**.
7. The screen MUST show a build number that matches the workflow run, for
   example `Version 0.1.0 (build 7.1)`. Tell the dev lead the build number you
   see. (The first build read "Hello from MobileFlow"; builds from card #0005
   on open the storage probe, titled "MobileFlow probe".)

## Install route

TestFlight internal testing is the only install route in use. It needs no
registered device and no Mac, and Apple's help says internal testers can use
each build for 90 days. Ad hoc builds, development builds and external
TestFlight testing are out of scope for card #0002. The card leaves the
distribution method beyond this to a decision before the storage prototype
ships.
