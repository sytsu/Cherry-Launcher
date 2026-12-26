# Cherry: project overview

Cherry is a Minecraft: Java Edition launcher for iPhone and iPad. It is a fork of Air, which is a fork of Amethyst. Bundle ID: `com.sytsu.cherry`.

## Layout

- `Natives/`: the iOS app (Objective-C, C, C++): screens, app start, Java launch, renderers
  - `AI/`: AI assistant
  - `authenticator/`: Microsoft, local, demo and third-party accounts
  - `customcontrols/`: on-screen control layouts
  - `input/`: controllers, gyroscope, keyboard
  - `installer/`: Fabric, Forge, NeoForge and modpack installers
  - `external/`: third-party code
  - `resources/`: translations, frameworks and other bundled files
- `JavaApp/`: Java side. `src/launcher` starts Minecraft, `src/patchjna_agent` patches classes as they load
- `depends/`: downloaded Java runtimes. `artifacts/`: build output

The app binary is still called `AngelAuraAmethyst`. Scripts depend on that name.

## Building

Release builds run on GitHub Actions (`.github/workflows/development.yml`). A full local build needs Xcode, CMake, ldid, wget and JDK 8:

    make all

Options: `RELEASE=1`, `SLIMMED=1` (no Java runtimes), `TROLLSTORE_JIT_ENT=1` (.tipa), `PLATFORM=2` (iOS) or `7` (Simulator).

The `ui-tour` branch has scripts that open every screen in the Simulator.

## How a launch works

1. `main.m` checks the environment, redirects logs and sets up folders
2. `AppDelegate.m` and `SceneDelegate.m` create the window
3. `JavaLauncher.m` sets the JVM options and starts Java
4. `PojavLauncher` (Java) starts Minecraft

## Rules

- The minimum system is iOS 14.0. Guard newer APIs with availability checks.
- Write user-facing text in English with `localize()`, and add the key to `en.lproj`.
- Keep the Chinese search terms in `ModrinthAPI.m` and the pattern in `McLanPortDetector.m`: they match what users and Minecraft type.
- Don't add classes from Minecraft's packages (such as `com.mojang.blaze3d`) to `launcher.jar`. Forge refuses to start when two modules share a package. Patch them in `patchjna_agent` instead.
- Keep the credits to Air and Amethyst.
