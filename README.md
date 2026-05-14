# Hanvon macOS Driver

A lightweight reverse-engineered driver for older Hanvon USB drawing tablets on macOS, written in Swift using IOKit HID + CoreGraphics.

This project was created after discovering that many older Hanvon tablets are not officially supported on modern macOS systems.

It reads raw HID reports directly from the tablet and converts them into native macOS cursor + mouse events.

## Features

✅ Absolute pen-to-screen mapping  
✅ Left click with pen tip  
✅ Right click with pen side button  
✅ Click vs drag detection  
✅ Pressure support  
✅ Cursor smoothing / jitter reduction  
✅ No kernel extensions  
✅ Works on Apple Silicon and Intel Macs  

## Tested Hardware

### Tablet
- Hanvon HW Micro Drawing Tablet  
- USB Vendor ID: `0x0B57`
- USB Product ID: `0x8030`

### macOS
- Tested on Apple Silicon Macs running modern macOS

## How it works

The tablet exposes itself as a standard USB HID device.

This project:

1. Connects to the HID device using `IOKit`
2. Reads raw input reports
3. Decodes:
   - X coordinate
   - Y coordinate
   - Pen pressure
   - Tip state
   - Side button state
4. Sends native mouse events using CoreGraphics

## Requirements

- macOS
- Xcode Command Line Tools

Install:

```bash
xcode-select --install
