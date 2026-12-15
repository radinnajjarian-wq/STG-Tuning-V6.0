# STG Tuning V6.1 / STG-Kernel

**Studio:** In Explorer select StarterPlayer → StarterPlayerScripts, then Insert from File → `dist/STG.rbxmx`. Confirm one LocalScript named STG-Velocity with nine ModuleScript children. Test with Play in your own experience. Do not also install the standalone bundle. If importing is unavailable use the standalone method below.

**Phone + GitHub:** Create an empty public repository with README, open Code → Codespaces → Create codespace. In the browser editor use Explorer → Upload to put `STG-V6.1-GitHub.zip` in the repository root. From the terminal run:

```sh
unzip -o STG-V6.1-GitHub.zip && rm STG-V6.1-GitHub.zip
git add . && git commit -m 'Install STG-Kernel 6.1' && git push
```

If your token cannot push workflows, use the GitHub website to create `.github/workflows/check.yml` separately, or use GitHub Desktop. Codespaces availability and usage limits depend on account. Stop the codespace when finished. Uploading only a ZIP through GitHub's repository page does not unpack it.

### Install or publish

For your own Roblox experience: copy `dist/STG.client.lua` into a LocalScript in StarterPlayer > StarterPlayerScripts. Respawn the car, sit in the driver seat, run one version only. Use × to unload. A normal Roblox LocalScript cannot use the external loadstring shortcut. Client effects do not provide server authority.

For GitHub: extract the archive. Create an empty **public** repository and publish the extracted project contents at the root, not inside a nested directory. GitHub Desktop: add/create a repository for the extracted folder, commit, then Publish repository with Keep private unchecked. Include `.github/workflows/check.yml` (hidden on some systems). Alternatively run from that folder:

```sh
git init -b main
git add .
git commit -m "STG V6.1 Kernel"
git remote add origin https://github.com/OWNER/REPO.git
git push -u origin main
```

Replace OWNER and REPO first. With GitHub Actions enabled, open Actions → Build and check STG → successful push → Summary. Copy the revision-specific loader shown there. This is for authorized clients supporting `game:HttpGet` and `loadstring`, not Studio LocalScripts. It fetches one bundle, not many network modules. Inspect source before running; a branch URL can change. Do not put any credentials in a loader. If Actions is disabled, replace OWNER, REPO and the full COMMIT_SHA in `loader.lua` yourself. Verify the raw link returns Lua, not HTML or a 404. The loader does not automatically follow updates.

### Drive

* Immersion → Velocity 3D: Tour, Sport (default), Attack or Off. Speed FOV controls lens expansion independently. Attack couples lean to lateral G, pitch to acceleration/braking and short recoil to gear changes. Forward-facing local neon streaks start at 65 km/h by default. Set Body motion and Streaks to zero for lens only, or Off for no Velocity camera. Lite skips wheel and streak effects. Track HUD streaks are separate and default off. Use Off if motion is uncomfortable.
* Dynamics → Street, Circuit or Sprint sets pedal curve/response, slip thresholds, front brake balance and adaptive damping. These are starting points, not measured gains. TCS/ABS must be enabled for the corresponding thresholds. Pedal mapping affects combustion throttle; EV drive keeps direct pedal response. Circuit turns on adaptive damping. No profile changes your engine, gearbox or saved slots. Save to a session slot before changing profiles.
* Transmission → Redline Shifting + automatic D for high-demand shifts. Corner hold is in hundredths of a G. Existing four corners, spring stops, garage, plugins, localization and STG54Bank remain. See legacy notes for vehicle and audio setup; use the V6 script instead of the V5.5 file. Audio is synthetic and requires permitted Roblox uploads.
* Telemetry → FPS and rolling P95 frame time over up to 180 frames, splits, slip and G data. These measure the whole client, not just the script. Timing depends on scale and physics, not certified performance.

### Development

`src/STG-Kernel.lua` controls installation, startup rollback, session listeners and reverse-order cleanup. Each `src/modules/STG-*.lua` returns a factory. The integration layer passes dependencies via `kernel.install`, once per service. `src/*.luau` are ordered shared-scope sections, not standalone ModuleScripts. `build.py` creates both the Studio module tree and a single bundled client with the same factories. The Studio build requires local ModuleScripts, never web requests. The GitHub build fetches no additional source files. Edit source, run `python3 build.py`, `npm install --no-save --ignore-scripts luau-web@1.5.1`, `node test.mjs`, then commit source and dist together. CI rejects stale bundles. Tests compile Luau and exercise calculations and a mock camera, not Roblox rendering or device compatibility.

### Comparison protocol

No DS90 VX result is assumed. Use the same car, gear ratios, power, tires, route, device, server conditions and graphics. Disable extreme acceleration and other unmatched assists. Respawn and reset bests between builds. Alternate builds over five paired passes; compare medians and keep failure counts. Use the same external timer/profiler for both. Record acceleration, braking from a fixed entry speed, lap times, top speed, frame times, dropped frames, control latency, memory and stability. Compare readability, controls, sound, perceived speed, feature coverage and localization separately. Re-run with visuals disabled to isolate their cost.
