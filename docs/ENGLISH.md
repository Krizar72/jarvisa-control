# Jarvisa 2.0 — A Skydive-inspired assistant for Mac

**Jarvisa aims to bring the Skydive experience closer to Mac users.** Describe an outcome, let the assistant inspect the screen, and check what changed after each action. Jarvisa is an independent project by Krizar, developed with Codex. It is not affiliated with OpenAI.

[Download the universal Mac app](https://github.com/Krizar72/jarvisa-control/releases/download/v2.0.0-beta.2/Jarvisa-Control-2.0.0-beta.2-macOS-universal.zip) · [SHA-256](https://github.com/Krizar72/jarvisa-control/releases/download/v2.0.0-beta.2/Jarvisa-Control-2.0.0-beta.2-macOS-universal.zip.sha256) · [Italian guide](../INSTALLAZIONE.md) · [Test data](misure-beta-2.json)

## What happens when a button moves to another display?

In a test app with three windows on three displays, an external AI chose four actions, one at a time. After the second action, the **Verify** button moved from the left display to the right. The assistant found it again, finished the procedure and the client confirmed **Completed** on all three displays. This single run took **18.2 seconds** including the final check.

Jarvisa Control provides native macOS screen capture and input through a local Model Context Protocol (MCP) server. Your client provides the AI, planning and result verification. The Mac app includes no AI model or voice service. If your client uses an online provider, screen images, app names and other requested data can leave your Mac.

## What changed in 2.0 beta 2?

- **Two or three displays per request.** `capture_displays` captures in parallel, preserves the requested order and returns dimensions and origins for each display. macOS 14 or later is required. Single-display capture remains available on macOS 13.
- **Native buttons by name.** `inspect_buttons` reads visible native buttons in the foreground app. A uniquely identified, enabled button can receive a single-use reference valid for up to 12 seconds.
- **A checked press.** For authorized, reversible navigation, `press_button` waits one second and rechecks the app, window, identity, label, position and visibility. If the target changes before the press, inspect again. A successful response means macOS accepted the press. Check the outcome before continuing.
- **Profiles.** General, Studio and up to 18 custom profiles let compatible clients use language, assistant name, listening pause, response length and text-only preferences during playback. These settings grant no permissions.
- **12 tools.** The optional local plugin exposes its catalog before starting the native process. The first call starts the server. Reconnect after updating.

Generic mouse and keyboard commands retain a three-second countdown. Press **Esc** or use **STOP controllo** to cancel pending input. Leave sensitive confirmations to the user. Some custom controls and protected windows may be unavailable.

## Try it

1. Download the ZIP and its matching checksum. Run `shasum -a 256 -c Jarvisa-Control-2.0.0-beta.2-macOS-universal.zip.sha256` in the same folder. The app is ad hoc signed and has not been notarized by Apple. macOS may block it.
2. Copy **Jarvisa Control.app** to **Applications**. Open it from the pointer icon in the menu bar. Allow Screen Recording and Accessibility only for the features you need.
3. Add the `jarvisa-control` entry from [MCP.example.json](../MCP.example.json) to a compatible client. Adjust the executable path if needed. Start a fresh session.
4. Ask the client to read `get_status`, `list_apps` and `list_displays` with control disabled. Then ask it to list the visible buttons in a test window without pressing anything.

The **Control + Option + Command + S** shortcut copies a fresh capture of the selected display to the clipboard and tries to paste it into the active ChatGPT composer. Review the image and destination before sending.

## Build and verify

With Apple command line tools, Python 3 and Ruby installed, run these checks from the repository root.

```sh
bash ./build.sh universal
bash ./test.sh
python3 Tests/mcp_smoke.py --profiles-only --app "dist/Jarvisa Control.app"
python3 Tests/lazy_mcp.py --app "dist/Jarvisa Control.app"
```

These checks do not capture the desktop or send input. Without `--profiles-only`, the smoke test can save screenshots and private app details. The separate `--live-input` option can control TextEdit.

A fixed test client completed two tasks in **5.84 s** and **7.51 s** (median of three runs each). The beta 1 references were **16.65 s** and **21.67 s** (one run each). The newer client used native controls and parallel final checks in place of sequential OCR after every step. These results are specific to those tasks and include client processing. The external AI test was separate.

The universal app includes arm64 and x86_64. This beta was run on Apple Silicon only. The Intel build produced a Swift compatibility library warning. [Detailed measurements and limitations in Italian](BETA-2.md).
