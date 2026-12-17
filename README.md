# stillworld — Claude FM-inspired wallpaper for macOS

An ever-changing ASCII landscape for your Mac. Mountains, water, weather and fictional cosmic environments are drawn with native Menlo glyphs, not a video or a collection of wallpaper images. Inspired by [Claude FM](https://www.youtube.com/watch?v=tRsQsTMvPNg), independently implemented in Swift. Not affiliated with Anthropic or Spotify.

<img width="1470" height="956" alt="Screenshot 2026-12-17 at 4 12 58 PM" src="https://github.com/user-attachments/assets/734f7d0d-f9b1-45f4-87c2-b80e397238bd" />
<img width="1470" height="956" alt="Screenshot 2026-12-17 at 4 18 05 PM" src="https://github.com/user-attachments/assets/a3e3fbbd-b812-4faa-bc35-390a81ea7d28" />
<img width="1193" height="657" alt="image" src="https://github.com/user-attachments/assets/f7fb3418-e5f9-4e5c-9d8d-2a33394c6120" />


**Current version: v1.8.3 — Soft Focus.**

## Install

Requires macOS and Apple's Command Line Tools. The wallpaper itself does not require Python, an API key or a subscription. Installing Apple's Command Line Tools may require administrator authorization. Spotify and online weather are optional.

1. Download the repository using **Code → Download ZIP** on GitHub and extract it.
2. Open Terminal. If you do not already have the Apple Command Line Tools, run `xcode-select --install` and finish the installer.
3. Type `bash ` (including the space), drag `install.command` from the extracted folder into Terminal, and press Return.

Alternatively, from the extracted repository folder:

```sh
bash install.command
```

The script builds and ad-hoc signs the app, installs it in `~/Applications/Stillworld.app` and launches it. An **≋** icon appears in the menu bar. To start it again, open that app in Finder. To start at login, add it in System Settings → General → Login Items (the label varies by macOS release).

This is a source build, not a notarized download. If the compiler fails, check `xcode-select -p` and `xcrun swiftc --version` and resolve any Apple toolchain errors before rerunning. Do not disable Gatekeeper.

## Make it yours

| Menu | What it does |
| --- | --- |
| Scene | Automatic journey or lock an individual environment |
| Appearance | Graphite (milk and ink), Paper or Midnight |
| Weather preview | Live, clear skies, monsoon or mist |
| Fictional terrain events | Auto, none, volcano or tornado |
| Frame rate | 8, 15 or 24 FPS |
| Spotify now playing | Connect, preview or hide the music display |
| Focus timer | Named countdown with independent background settings |
| Pause animation | Freeze the landscape |

The landscape is generated from seeded noise in world space with no designed loop or pre-authored map. Clouds and rain can reach the top of the display. A desktop-level window sits behind Finder icons, including the menu-bar region, on each display. Menu-bar transparency depends on macOS. Rendering pauses during sleep. Volcanic and tornado effects are fictional, not warnings or forecasts.

### Scene journey

Choose **≋ → Scene** to stay in one of seven environments or begin an automatic journey:

- **Earth / live landscape:** procedural mountains, lakes, clouds and optional live weather.
- **Event horizon:** an anchored black hole with flowing accretion filaments and foreground mountains.
- **Deep-space nebula:** a centered spiral structure with shifting gas textures.
- **Lunar frontier:** an anchored moon above rolling terrain.
- **Midnight fjord:** open water with animated ripples and a night sky.
- **Aurora over the mountains:** layered ridges with shaded faces and flowing atmospheric curtains.
- **Ringed planet / deep-space voyage:** continuous exploration of procedurally generated planets, moons, asteroids, dust lanes and occasional comets.

The automatic journey changes scenes every three minutes using an eight-second character dissolve. Shooting stars appear in the four space environments. The astronomical effects are artistic approximations, not real local sky conditions or a general-relativistic simulation. Weather and fictional terrain events affect Earth only.

### Focus timer

Open **≋ → Focus timer → Start timer…** and enter hours (0–99), minutes (0–59) and an optional name. A blank name becomes `TIMER`. The countdown appears centered above the Dock in compact native Menlo typography, with `MM:SS` or `HH:MM:SS` formatting. It continues during sleep or paused wallpaper animation and disappears when finished.

Use **Focus timer → Timer background** to select floating text or dark graphite independently of the Spotify widget. In v1.8.3, floating mode fades individual landscape glyphs smoothly instead of painting a gray panel; dark terrain silhouettes are preserved. Choose **Stop timer** or turn off **Enable focus timer** to cancel a countdown. Background and enabled preferences are saved locally, but active timers are not restored after an app restart.

### Optional: live weather

Stillworld starts offline. To enable [Open-Meteo](https://open-meteo.com/) weather:

1. Choose **≋ → Set weather location…**.
2. Enter approximate coordinates for a city of your choice as `latitude, longitude`. You may paste the pair into your clipboard and choose **Use clipboard** instead.
3. Choose **Enable live weather** (or **Use clipboard**). In **Weather preview**, select **Live weather**.

Coordinates are rounded to 0.1 degrees before storage and transmission. The app fetches model-estimated weather about every ten minutes when awake and uses its last available conditions when offline. To stop requests and remove the saved location and weather cache, select **Disable live weather**. No GPS or automatic IP geolocation is used. The free Open-Meteo service is for non-commercial use; see its [terms](https://open-meteo.com/en/terms).

### Optional: Spotify now playing

Uses your own Spotify Personal Web API app and read-only account authorization, not the Mac's Now Playing service. Playback can be on any device using the connected account, including a phone or tablet. Spotify's current Personal API setup requires an eligible Premium app owner; account and API access rules can change.

1. Open the [Spotify Developer Dashboard](https://developer.spotify.com/dashboard), create a Personal app named Stillworld and select Web API if prompted.
2. Add this exact redirect URI to the app settings and save:

   ```text
   http://127.0.0.1:43821/callback
   ```

3. Copy your **Client ID**, not your Client Secret.
4. In Stillworld, choose **≋ → Spotify now playing → Connect / reconnect Spotify…**. Paste the ID or choose **Paste Client ID & Connect**.
5. Authorize in the browser with the Spotify account you use for playback. Return to Stillworld and start a song.

The song and artist appear in the top-right corner and disappear when playback stops. Long titles scroll. In **Music background**, choose floating text with dimmed landscape characters or a charcoal strip. **Preview sample animation** works without an account. The integration polls approximately every five seconds during normal playback, backs off on API errors and renews tokens locally. It does not play or control music.

If authorization fails, check the redirect URI and Client ID, confirm Personal API eligibility and any dashboard account-access requirements, then reconnect. If the callback port is occupied, close the conflicting service and retry. A 403 indicates access restrictions; a 429 indicates throttling. See Spotify's [getting started guide](https://developer.spotify.com/personal/documentation/web-api/tutorials/getting-started) and [PKCE documentation](https://developer.spotify.com/personal/documentation/web-api/concepts/authorization-code-pkce-flow).

## Privacy

- No embedded account credentials, personal location, telemetry, analytics or external app backend.
- Weather is opt-in; approximate coordinates and ordinary connection metadata are sent directly to Open-Meteo. Coordinates and the last response are stored in local preferences. Disable live weather to clear both.
- Spotify uses Authorization Code with PKCE and the `user-read-currently-playing` scope. The Client ID is stored in local preferences; refresh tokens are stored in macOS Keychain, while access tokens and current song metadata remain in memory. Disconnect Spotify removes the stored refresh token; you can also revoke access from your Spotify account settings. Spotify receives the usual authorization and playback API requests.
- Focus timer names, durations and preferences stay on the Mac; no timer data is sent to an external service.
- No location or Spotify configuration is needed for installation or tests. Never commit your local preferences, Keychain contents, screenshots containing personal information or credential files.

## Build and test

```sh
bash test.command
bash install.command --build-only
```

The first command runs platform-independent Swift tests (terrain, seven scenes and transitions, weather settings, metadata, OAuth callback parsing, music animation, focus countdown and per-glyph background fading). The second compiles and signs against the macOS SDK without installing or launching the app. The GitHub Actions workflow runs both on macOS.

Source layout: `World.swift` contains the procedural world and weather model; `Scenes.swift` generates the cosmic and atmospheric environments; `Focus.swift` implements countdown logic; `Music.swift` contains playback metadata and overlay math; `Spotify.swift` handles OAuth and polling; `App.swift` implements the AppKit renderer and menu. The `.swift.txt` files are standalone test entry points.

Current release validation (v1.8.3): the Swift regression suite passed on Linux, including 720 terrain frames, 609 scene frames and 1,001 monotonic fade samples. Shell syntax and Swift source parsing also passed. The macOS Actions workflow checks the native build; desktop/Spaces behavior and live Spotify authorization require testing on a Mac.

## Update or remove

To update, quit Stillworld if it is running and rerun the new version's installer. The installed application keeps the same bundle identifier and local preferences. Updating from an older build with a fixed weather location requires configuring weather again.

To remove the app, disconnect Spotify and disable live weather, choose **Quit Stillworld**, remove it from Login Items if configured, and move `~/Applications/Stillworld.app` to the Trash. Your original system wallpaper remains unchanged. If you also want to clear local preferences, after quitting run `defaults delete local.stillworld.wallpaper` in Terminal.

## Credits

Visual inspiration: [Claude FM — music for thinking and building](https://www.youtube.com/watch?v=tRsQsTMvPNg). Weather data: [Open-Meteo](https://open-meteo.com/). Optional playback metadata: [Spotify Web API](https://developer.spotify.com/). No Claude FM video, audio, mascot or original rendering code is bundled. README.md was generated by AI. 
