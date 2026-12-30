# To the App Store, step by step

For somebody who has never published an app. Nothing in this repository buys, uploads or publishes anything: every step marked
**You** needs your Mac, your Apple account or your decision. Apple's rules below were read in December 2026; check the linked page
names in App Store Connect Help when you get there, because they change.

## Trying it on your own iPad
Paste this line into the Terminal of a Mac that has Xcode. It is the same line for every update:

`bash -c "$(curl -fsSL https://raw.githubusercontent.com/baysan2608/ClaudeToken/claude/kind-noether-t8enqd/tools/scripts/ipad.sh)"`

It fetches the project (`~/Fourfold`), Godot and its iOS template (about 600 MB together), tells you what only you can do (sign in to Xcode with your
Apple ID, cable, Trust, Developer Mode), then exports, builds, signs, installs and starts. With a free Apple ID the app opens for 7 days.
Tested on Linux with the Mac's old bash and stand-ins for Apple's tools, not yet on a Mac.
After ten minutes of play open Settings, About: "How it runs on this device" lists device, start, speed and quality. A screenshot of it tells what no computer here can measure.

## 0. What is ready
| Item | State |
|---|---|
| Xcode project | `tools/scripts/export_ios.sh <TEAM_ID> release` writes `build/ios/Fourfold.xcodeproj` (iPhone and iPad, landscape, iOS 17 or later, A12 or newer) |
| Check of what is exported | `tools/scripts/check_export.py` (Linux or Mac): launch picture, icons, Info.plist, privacy manifest, no tests or tools in the pack |
| Launch | No engine logo. One plain colour (`#17191F`) from the launch picture to the title; the title is there before the court is loaded |
| Test tools | The rows "Debug overlay" and "Dev tools" in Settings exist only in debug builds and builds with the feature `testlab`; a release has neither |
| Shaders | Baked into the pack by a Mac export (A14 and newer); the script stops in release mode when they are missing |
| Icon | light, dark and tinted, `tools/icon/render_icon.py`; for a layered icon see step 7 |
| Info.plist | Action games, Game Mode, extended gamepad, full screen, no non-exempt encryption |
| Privacy manifest | made by the export: reasons for file times, boot time and disk space; no tracking, no data collected |
| Content | original, made by scripts in this repository. Engine and font licences: Settings, About and licences |

## 1. Accounts and tools (You, once)
1. Join the Apple Developer Program (developer.apple.com, Account, Enroll; yearly fee). Write down the 10-character **Team ID** under Membership.
2. A Mac with Xcode. Uploads need Xcode 26 now and **Xcode 27 (macOS 26.6 or later) from April 2027**; take 27 if you can.
   Start Xcode once and let it install the iOS platform. Settings, Accounts, add your Apple ID.
3. Godot 4.7.2 in `/Applications`, and once Editor, Manage Export Templates, Download.
4. Decide **before the first upload**, because it can never be changed afterwards: the bundle id. It is `com.fourfold.lab`; replace it
   in `game/export_presets.cfg` (`application/bundle_identifier`) with one under a domain or name that is yours.
5. See whether the name is still free: App Store Connect, Apps, +, New App tells you at once. Also search the trademark registers of your
   main markets (USPTO, EUIPO). This has **not** been done.

## 2. Export
```
tools/scripts/test_all.sh --import
tools/scripts/export_ios.sh <TEAM_ID> release      # a Godot window opens for some minutes: it bakes the shaders; leave it alone
python3 tools/scripts/check_export.py --shaders build/ios
```
Both must end without a fault. "No baked shaders" means that the window did not open (no display, or run over ssh): run it in the
Mac's own Terminal. Version: `application/short_version` (0.1.0 now, 1.0 for the store) and `application/version` (the build number:
**one higher for every upload**) in `game/export_presets.cfg`.

## 3. On your own iPhone (first time about 15 minutes)
1. Open `build/ios/Fourfold.xcodeproj`. In the left column click the blue project, target Fourfold, **Signing & Capabilities**.
2. Tick **Automatically manage signing**, choose your **Team**. A red line about the bundle id means that it is taken: step 1.4.
3. Same page, + Capability, **Game Controllers**, tick Extended Gamepad (the App Store badge needs it). **Game Center** is not needed.
4. Connect the phone by cable, tap Trust. On the phone: Settings, Privacy & Security, **Developer Mode** on; it restarts.
5. Top of the window: scheme Fourfold, your phone. Product, Scheme, Edit Scheme, Run, Build Configuration **Release** (Debug is slower and
   says nothing about speed). Then the Run button.
6. "Untrusted Developer" on the phone: Settings, General, VPN & Device Management, your name, Trust.
7. Do the 30-minute checklist in `docs/PERF.md`. Its results decide the quality table and which devices you support.

## 4. TestFlight
1. App Store Connect, Apps, **+ New App**: iOS, name, main language, your bundle id, any SKU (for example `fourfold-1`), Full Access.
2. Xcode: device **Any iOS Device (arm64)**, Product, **Archive**. In the Organizer: **Distribute App**, App Store Connect, Upload.
   * "has conflicting provisioning settings": Signing & Capabilities, automatic signing off and on again. The export sets the identity
     `Apple Development` for release as well; Xcode signs anew for the store at the upload.
   * "Invalid Signature" at the upload has been seen when the team's name has letters outside English. Update Xcode, then ask Apple's support.
3. Ten to thirty minutes later: App Store Connect, TestFlight. **Internal Testing**, +, add yourself (up to 100 people of your team, no
   review). External testers (up to 10 000, by link) need a short review of the first build.
4. Install through the TestFlight app and do the checklist once more: this is the first build that is really the store's.

## 5. The product page
| Field | Prepared answer |
|---|---|
| Category | Games: Action. A second one is not needed |
| Subtitle (30 characters) | `Four elements. One duel.` |
| Support URL, privacy policy URL | **You**: both must be reachable pages. The policy can say that the app collects nothing and sends nothing |
| Copyright | **You**: year and your name or company |
| Availability | all countries; for Vietnam, Korea and Brazil App Store Connect shows its own rating, see step 6 |

Description (draft, every sentence is true of this build): *Duels in which earth, water, fire and air are real things in the court. Stone
has weight, water freezes, ice melts, lava cools. What you throw can be taken, turned and sent back. Learn it in short lessons, prove it in
trials, then face five rivals who play by the same rules as you. Offline. No account, no advertisements, no purchases, nothing collected.*

### Pictures
Up to 10 for each size, PNG or JPEG, **no transparency**, landscape.

| For | Size in pixels | Needed |
|---|---|---|
| iPhone 6.3" | 2622 x 1206 (or 2556 x 1179) | yes |
| iPhone 6.9" | 2868 x 1320 | recommended |
| iPad 13" | 2752 x 2064 (or 2732 x 2048) | yes, because the game runs on iPad |
| iPhone Duo | 2034 x 1398 outside, 2853 x 2007 inside | from April 2027 |
| Product page header (iOS 27) | 3840 x 1646, or 5244 x 2950 for header and search | when App Store Connect asks |

On a device: press both side buttons in a fight; nothing else has the real picture. Drafts from this repository (slow, drawn by the CPU):
`tools/scripts/capture.sh flagship:12 build/shots --size 2622x1206 --every 1 -- --nohud`. Six pictures, one idea each: a stone taken over, a
frozen pool, lava meeting water, a perfect guard, a rival's face at the start, the path of lessons.

### Preview film (optional, up to 3)
15 to 30 seconds, at most 30 pictures a second, H.264 or ProRes, 1920 x 886 on iPhone, 1600 x 1200 on iPad, only what the app shows. It plays
without sound first, so the first two seconds have to work silently. Record on the phone (Control Centre, Screen Recording) and cut in iMovie or
QuickTime.

### Accessibility labels
Voluntary for now. Claim only what holds in **every** common task, first launch and settings included. Candidates after a check on the device:
**Reduced Motion** (Settings, Reduced motion) and **Differentiate Without Color Alone** (every element has its own shape). Not VoiceOver,
Voice Control or Larger Text.

## 6. The questions
**Age rating** (App Information, Age Rating). Answer what is in the game:

| Question | Answer |
|---|---|
| Cartoon or fantasy violence | **Frequent** |
| Realistic violence, prolonged graphic or sadistic violence, guns or other weapons | None |
| Profanity, horror, alcohol, tobacco, drugs, medical content, sexual content, nudity | None |
| Gambling, simulated gambling, contests, loot boxes | None / No |
| Web access, user-generated content, messaging, chat, social media, advertising, shared location, dating | No |
| Parental controls, age assurance in the app | No |

Expected: **13+** (12+ in Korea and Vietnam, A12 in Brazil). "Realistic violence" has "combat between characters" among its examples: the
fighters are stylised and without blood, which is why None is proposed, but this is your declaration. Infrequent would also give 13+.
Korea's own rating number (GRAC) can be added later; Vietnam may ask for a licence number, or leave Vietnam out.

**App privacy**: Get Started, "Do you or your third-party partners collect data from this app?" **No**. The page then says *Data Not Collected*.

**Export compliance**: nothing to answer: `ITSAppUsesNonExemptEncryption` is `false` in the build. If you are asked all the same: the app has
no encryption of its own.

**EU trader status** (Business, Agreements): **You**. A paid app makes you a trader in almost every case; your address and telephone number are
then shown on the page in the EU. Without the answer the app is not sold there.

**Agreements, tax, bank** (Business): **You**. A paid app needs the Paid Apps agreement to be *Active*; begin early, it can take days.
Small Business Program (15 instead of 30 percent): apply separately.

**Age laws** (Texas, Utah, Louisiana, California, Brazil): Apple passes on an age range where a law demands it. The game has no chat, no purchase
and no account; whether you have to do anything is a question for a lawyer, not for this repository.

**Price**: **You**. Advice: paid once, no purchases inside. Equal rules for both fighters is what the game promises, and anything sold inside
would work against it. Look at five paid action games of about this length on the day and take a price between them, one that you will not have to
lower in the first month. Changing the price later is one click, but going from paid to free annoys the first buyers.

## 7. Layered icon (optional)
Godot 4.7.2 cannot put an `.icon` file into the project. `tools/icon/render_icon.py --only layers` renders the three layers into `tools/icon/layers/`.
In Apple's Icon Composer: new icon, add plate, bronze and blades from the back to the front, save as `AppIcon.icon`, drag it into the Xcode project
(target Fourfold) and set General, App Icon to `AppIcon`. This has to be repeated after every export. The flat icons work without it.

## 8. Send it in (You)
Version page: choose the build, fill in the contact for the review and a note for it: *Fourfold is an offline action game. No account. To see a fight at once:
Play. Free play and trials are open from the start under Practice; the duels open one after another on the Training Path.* Release **manually**, so that you decide the day. Add for Review, Submit. The usual answer
takes one or two days. A nomination for featuring (App Store Connect, Featuring, Nominations) goes in at least two weeks and better three months before the day.

## 9. iPhone XS, XR, 11, SE (2nd), iPad mini 5, Air 3, iPad 8 and 9: decide before the sale
These have an A12 or A13. Godot 4.7.0 to 4.7.2 has a fault in its Metal driver there: a transparent effect (water, haze) can be drawn with another
effect's settings. It was reported on an iPhone 11; it has not been seen here because nothing has run on a device yet. Baked shaders do not help these
devices either (they are compiled for A14), so their first start is slow. An app cannot demand A14 in the App Store. The choices:

| Choice | For | Against |
|---|---|---|
| Godot 4.8 | the fault is fixed there | a new engine version: everything has to be tested again; open engine reports (126383, 126738, 126723) speak of slower compute, more memory and shaders compiled in mid-fight there |
| Godot 4.7 branch, own export template | smallest change to the game | you build and keep the template yourself (Xcode, about an hour) |
| Leave it, say "iPhone 12 or newer recommended" | nothing to do | buyers with older phones may see it, and ask for their money back |

Borrow one iPhone 11 for step 3 before deciding.
