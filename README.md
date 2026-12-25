# Judgy: a rude, private app for your Colmi R09 ring

Judgy reads everything your Colmi R09 records over Bluetooth, keeps it only on your iPhone, and judges you for it.

**What it tracks:**
- Heart rate, every 5 minutes, with resting heart rate worked out from your sleep
- Sleep stages: deep, light, REM and awake
- Blood oxygen (SpO2), by the hour
- Stress and HRV, every 30 minutes
- Skin temperature, every 30 minutes, compared against your own normal
- Steps, distance and calories, in 15-minute blocks
- Spot checks of heart rate and SpO2 on demand

There are no accounts, no cloud and no analytics.

> Not a medical device. Ring sensors are approximations. Judgy drops the jokes when a reading looks genuinely worrying, but it's still a $20 ring and an app that calls you a houseplant.

---

## Quick install: the ready-made IPA

Each push to `main` makes GitHub build a fresh **unsigned** `Judgy.ipa` and attach it to the [latest release](../../releases/latest). Your iPhone will only install an app that's signed, so sign it with your free Apple ID using **Sideloadly**:

1. Download `Judgy.ipa` from the latest release.
2. Install [Sideloadly](https://sideloadly.io) on your Mac and open it.
3. Plug in your iPhone, unlock it, and tap **Trust** if it asks.
4. Drag `Judgy.ipa` into Sideloadly, enter your Apple ID, and click **Start**. If it complains about the bundle ID, tick the option that lets Sideloadly change it.
5. On the iPhone, go to **Settings → General → VPN & Device Management**, tap your Apple ID and choose **Trust**.
6. Turn on **Settings → Privacy & Security → Developer Mode** if it asks, then restart the phone.
7. Open Judgy and jump to [Step 7: Pair the ring](#step-7-pair-the-ring).

The signature still expires after 7 days. To renew, run Sideloadly again with the same IPA and Apple ID. That installs over the old copy, so your data stays.

AltStore works too, if you'd rather use that. Prefer to build it yourself? Follow the steps below.

---

## What you need

- A Mac. Xcode 16 or newer needs **macOS 14.5 or later**.
- An iPhone on **iOS 17 or later**, and a USB cable for the first install.
- A free Apple ID. No paid developer account is needed.

## Step 1: Check whether Xcode is installed

Open **Terminal** (press ⌘-Space and type "Terminal"), then run:

```bash
xcodebuild -version
```

- If it prints `Xcode 16.x` or higher (for example `Xcode 26.x`), Xcode is ready. Skip to Step 3.
- If it prints an older version, update Xcode from the App Store.
- If it says the tool requires Xcode, or that only the Command Line Tools are installed, Xcode isn't installed. Go to Step 2.

To check your macOS version, click  → About This Mac.

## Step 2: Install Xcode

1. Open the **App Store** on your Mac, search for **Xcode**, and click **Get**. It's free, but the download is large (about 10 GB or more), so give it a while.
2. Open Xcode once. Accept the license and let it install its extra components.
3. When it asks which platforms to install, tick **iOS**. You need the iOS platform to build for your iPhone.
4. In Terminal, point the command-line tools at Xcode and confirm the version:
   ```bash
   sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
   xcodebuild -version
   ```

If the App Store says your macOS is too old for the current Xcode, update macOS first. If you can't update, tell me your macOS version and I'll make a project file that works with an older Xcode.

## Step 3: Add your Apple ID to Xcode

Go to Xcode → **Settings…** → **Accounts** → **+** → **Apple ID**, and sign in. This creates a free "Personal Team" that you'll use to sign the app.

## Step 4: Open and configure the project

1. Unzip `Judgy.zip` and double-click **`Judgy.xcodeproj`**.
2. In the left sidebar, click the blue **Judgy** project, then the **Judgy** target, then the **Signing & Capabilities** tab.
3. Tick **Automatically manage signing**, and set **Team** to *Your Name (Personal Team)*.
4. If Xcode shows a red error about the bundle identifier (for example "not available"), change **Bundle Identifier** to something unique, such as `com.yourname.judgy`.

## Step 5: Prepare your iPhone

1. Plug the iPhone into the Mac and tap **Trust** on the phone if it asks.
2. Turn on Developer Mode: **Settings → Privacy & Security → Developer Mode → On**. The phone restarts. After it restarts, confirm **Turn On**.

   If you don't see the Developer Mode option yet, do Step 6 once and it will appear.

## Step 6: Build and run

1. At the top of the Xcode window, open the device menu and pick **your iPhone**, not a simulator. Bluetooth doesn't work in the simulator.
2. Press **▶ Run** (⌘R). The first build takes a minute.
3. The first launch will fail with an "Untrusted Developer" message. On the iPhone, go to **Settings → General → VPN & Device Management**, tap your Apple ID under Developer App, then tap **Trust**. Press ▶ Run again.

## Step 7: Pair the ring

1. If you set the ring up in QRing:
   - Unpair it there, and delete or force-quit QRing.
   - In **iPhone Settings → Bluetooth**, if the ring is listed, tap ⓘ → **Forget This Device**.

   Only one app can talk to the ring at a time.
2. Put the ring on its charger for a few seconds to wake it up.
3. In Judgy, tap **Find my ring**, allow Bluetooth access, and pick the ring. It usually shows up as `R09_XXXX`. If yours has a different name, turn on **Show all Bluetooth devices**.
4. Judgy then:
   - sets the ring's clock
   - turns on the most accurate tracking: heart rate every 5 minutes, plus all-day SpO2, stress, HRV and temperature
   - pulls the last 7 days of data.

   You can trade accuracy for battery life in the **Ring** tab. With everything turned on, expect roughly 3–4 days per charge.

## The 7-day thing (free Apple ID)

Apps signed with a free Apple ID stop opening after **7 days**. To renew:

- Plug in the phone, open the project, and press **▶ Run** again. That's it.
- **Don't delete the app.** Reinstalling over the top keeps all your data. Deleting the app deletes the data.
- Even if the app has expired and won't open, the data is still on the phone. Re-running from Xcode brings it back.
- The ring itself keeps about a week of history. As long as you renew within a week of the last sync, you won't lose anything.
- Export a backup now and then: **Ring tab → Export everything (CSV/JSON)**.

## Using it

| Tab | What's there |
|---|---|
| **Verdict** | Today's Judgment Score (0–100), a roast for every metric, and Judgy's face. Tap Judgy for a new insult. Pull down to sync. |
| **Ticker** | Heart rate, HRV, stress, SpO2 and skin temperature charts for any day. Buttons for live heart-rate and SpO2 spot checks. |
| **Naps** | Sleep stage chart, stage breakdown, and the last 7 nights. |
| **Shuffle** | Steps by hour, distance and calories, and the last 7 days against your goal. |
| **Ring** | Connection, battery, tracking settings, spice level, body profile, data export and a packet log. |

**Spice levels:** Mild 🥛 / Spicy 🌶️ / Unhinged 🔥. The insults target your data, never you as a person.

**Body profile** (optional, in the Ring tab): your height, weight, age and sex are sent only to the ring. They help it estimate stride length, which makes distance and calories more accurate.

**Syncing:**
- The app syncs when it opens, when you pull to refresh, and when the ring announces new data while the app is open or recently backgrounded.
- iOS doesn't let apps sync on a fixed schedule in the background, so open Judgy at least once every few days.

## How accurate is it?

This is the same Bluetooth protocol Gadgetbridge uses, and Gadgetbridge officially supports the R09. Some details:

- **Heart rate** is logged every 5 minutes at best. That's the ring's own limit. Resting HR is the lowest 15-minute average while you're asleep.
- **Spot checks** throw away the first couple of warm-up readings and take the median of the rest.
- **Skin temperature** isn't body temperature. It typically runs a few degrees lower. What's useful is the change from your own baseline, which Judgy learns over about a week.
- **Stress** is only kept for days you synced. The ring only hands over today's stress values.
- **Obvious sensor junk** (for example a heart rate of 0 or 255) is filtered out before it's saved.
- **Fit matters most.** A snug ring on the base of your finger gives much better readings than a loose one.

## If something goes wrong

- **Build errors in Xcode:** copy the red error text (and the file name) and send it to me. I wrote this on a Linux machine. All the ring-protocol and data code was compiled and unit-tested there, but the SwiftUI screens can only be compiled on your Mac.
- **Ring found but no data, or weird data:** go to **Ring tab → Packet log**, tap the share icon, and send me the log. It shows exactly what the ring said. The "R09+" variant may differ slightly from a plain R09, and the log lets me adjust the app.
- **Can't find the ring:**
  - Make sure QRing is closed and the ring is forgotten in iPhone Bluetooth settings.
  - Put the ring on its charger to wake it.
  - Toggle Bluetooth off and on.
- **"Personal Team" limits:** a free Apple ID can have at most 3 sideloaded apps on a device at once.

## Project layout

```
Judgy.xcodeproj      Xcode project (Xcode 16+ format; new files in Judgy/ are picked up automatically)
Config/Info.plist    Bluetooth permission text + background Bluetooth mode
Judgy/
  Core/              Ring protocol, packet parsers, data model, insights, the roast engine (pure Swift, unit-tested)
  Ring/              CoreBluetooth connection + sync logic, packet log
  Store/             On-device storage (JSON in Application Support), settings, CSV/JSON export
  UI/                SwiftUI screens, theme, the mascot
```

**Protocol credits:**
- [Gadgetbridge](https://codeberg.org/Freeyourgadget/Gadgetbridge) (Yawell/Colmi ring support)
- [tahnok/colmi_r02_client](https://github.com/tahnok/colmi_r02_client), whose real packet capture is used in the unit tests
