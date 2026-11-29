# MenuCal

A tiny native macOS menu bar calendar. Highly optimized - uses 0% CPU when idle and as little memory as possible.

Click the day-number icon in the menu bar to see a month view, with today highlighted, week numbers and previous / next month navigation. Right-click for **Launch at Login** and **Quit**.

It's built with plain Swift + AppKit (no SwiftUI, no Electron, no timers).

> **Status:** v1.0 implemented. See [AGENTS.md](AGENTS.md) for the design, constraints and test checklist.

## Requirements
- macOS 13 or newer.
- Apple Command Line Tools (`xcode-select --install`). Xcode is **not** needed.

## Build & run
```sh
make -C app          # build app/build/MenuCal.app
make -C app run      # build and launch
make -C app install  # copy to ~/Applications
make -C app clean
```

## Repository layout
- `AGENTS.md`: design, constraints and the implementation plan (for AI agents and developers).
- `app/`: everything else: Swift sources, resources and the Makefile.

## Image

![MenuCal macOS calendar](MenuCal-macos-calendar.png)
