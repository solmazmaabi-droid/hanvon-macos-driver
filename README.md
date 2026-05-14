# Hanvon macOS Driver

A lightweight reverse-engineered driver for older Hanvon USB drawing tablets on macOS, written in Swift using IOKit HID and CoreGraphics.

This project was created after discovering that many older Hanvon tablets are no longer officially supported on modern macOS systems.

Instead of relying on vendor drivers, this project reads raw HID reports directly from the tablet and converts them into native macOS cursor and mouse events.

---

## Features

- Absolute pen-to-screen mapping
- Pen tip = left click
- Pen side button = right click
- Tap vs drag detection
- Pressure support
- Cursor smoothing and jitter reduction
- No kernel extensions required
- Works on Apple Silicon and Intel Macs

---

## Tested Hardware

### Tablet

**Hanvon HW Micro Drawing Tablet**

USB identifiers:

- Vendor ID: `0x0B57`
- Product ID: `0x8030`

### macOS

Tested on:

- Apple Silicon Macs
- Modern macOS versions

---

## How It Works

The tablet exposes itself as a standard USB HID device.

This project:

1. Connects to the tablet using `IOKit`
2. Reads raw HID input reports
3. Decodes:
   - X position
   - Y position
   - Pressure
   - Pen tip state
   - Side button state
4. Converts input into native macOS mouse events using `CoreGraphics`

---

## Requirements

Install Xcode Command Line Tools:

```bash
xcode-select --install
```

---

## Installation

Clone the repository:

```bash
git clone https://github.com/YOUR_USERNAME/hanvon-macos-driver.git
cd hanvon-macos-driver
```

---

## Build

Compile:

```bash
swiftc main.swift -o hanvon-driver
```

Run:

```bash
./hanvon-driver
```

---

## Permissions

macOS requires Accessibility permission to control the mouse.

Enable:

**System Settings → Privacy & Security → Accessibility**

Then allow:

- Terminal
or
- iTerm

---

## Usage

### Pen Tip

- Tap = left click
- Press and move = drag

### Side Button

- Tap = right click
- Hold and move = right drag

### Pressure

Pressure values are captured from the tablet and attached to generated mouse events.

---

## Current Input Mapping

| Input | Action |
|-------|--------|
| Hover | Move cursor |
| Pen tip tap | Left click |
| Pen tip hold + move | Left drag |
| Side button tap | Right click |
| Side button hold + move | Right drag |
| Pressure | Mouse pressure value |

---

## Known Limitations

- Currently supports one Hanvon tablet model
- Eraser tip not detected on tested hardware
- Some professional art apps may require native tablet APIs instead of mouse events

---

## Future Plans

- Support more Hanvon models
- Pressure curve customisation
- Menu bar application
- Auto-launch on startup
- Per-app profiles

---

## Why This Project Exists

Older drawing tablets are often still fully functional but abandoned by official drivers.

This project keeps older hardware usable on modern macOS.

