cd ~/hanvon-hid
cat > main.swift <<'SWIFT'
import Foundation
import IOKit.hid
import CoreGraphics

let vid: Int = 2903
let pid: Int = 32816

// Smoothing / jitter
let ALPHA_HOVER: Double = 0.18
let ALPHA_DOWN: Double  = 0.35
let DEADZONE_PX: Double = 0.7

// Tap vs drag
let DRAG_START_PX: Double = 6.0   // increase to make clicks easier (8–10)
let RIGHT_DRAG_START_PX: Double = 6.0

// Optional
let PRINT_DEBUG = false

func map(_ value: Int, _ inMin: Int, _ inMax: Int, _ outMin: Double, _ outMax: Double) -> Double {
    if inMax == inMin { return outMin }
    return Double(value - inMin) * (outMax - outMin) / Double(inMax - inMin) + outMin
}
func clamp01(_ x: Double) -> Double { max(0.0, min(1.0, x)) }

let bounds = CGDisplayBounds(CGMainDisplayID())
let screenW = Double(bounds.width)
let screenH = Double(bounds.height)

// HID setup
let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
let matching: [String: Any] = [
    kIOHIDVendorIDKey as String: vid,
    kIOHIDProductIDKey as String: pid
]
IOHIDManagerSetDeviceMatching(manager, matching as CFDictionary)
IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))

guard let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>,
      let device = devices.first else {
    print("Tablet not found.")
    exit(1)
}

print("Tablet connected. Tip=left click/drag, side=right click/drag. Ctrl+C to quit.")

let reportLen = 64
var reportBuffer = [UInt8](repeating: 0, count: reportLen)

// Auto-calibration for X/Y
var minX = Int.max, maxX = Int.min
var minY = Int.max, maxY = Int.min
var sampleCount = 0

// Pressure calibration
var maxPressureSeen = 1

// Smoothed position
var haveSmooth = false
var smoothX: Double = 0
var smoothY: Double = 0
var lastPostedX: Double = 0
var lastPostedY: Double = 0

// Tap/drag state
enum ActiveButton { case left, right }
var armedButton: ActiveButton? = nil          // finger/pen is down but we haven't started drag/click yet
var draggingButton: ActiveButton? = nil       // we sent mouseDown and are dragging
var armStartX: Double = 0
var armStartY: Double = 0

func post(_ type: CGEventType, x: Double, y: Double, button: CGMouseButton, pressure01: Double) {
    let pt = CGPoint(x: x, y: y)
    guard let ev = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: pt, mouseButton: button) else { return }
    ev.setDoubleValueField(.mouseEventPressure, value: clamp01(pressure01))
    ev.post(tap: .cghidEventTap)
}

func buttonToCG(_ b: ActiveButton) -> CGMouseButton { b == .left ? .left : .right }

func clickOnce(button: ActiveButton, x: Double, y: Double, pressure01: Double) {
    let cg = buttonToCG(button)
    if button == .left {
        post(.leftMouseDown, x: x, y: y, button: cg, pressure01: pressure01)
        post(.leftMouseUp,   x: x, y: y, button: cg, pressure01: pressure01)
    } else {
        post(.rightMouseDown, x: x, y: y, button: cg, pressure01: pressure01)
        post(.rightMouseUp,   x: x, y: y, button: cg, pressure01: pressure01)
    }
}

// Main callback
let callback: IOHIDReportCallback = { _, result, _, reportType, reportID, report, reportLength in
    guard result == kIOReturnSuccess else { return }
    guard reportType == kIOHIDReportTypeInput else { return }
    if reportID != 2 { return }

    let bytes = report
    let len = Int(reportLength)
    if len < 8 { return }

    let status = bytes[1]
    let xRaw = Int(bytes[2]) | (Int(bytes[3]) << 8)
    let yRaw = Int(bytes[4]) | (Int(bytes[5]) << 8)
    let pressure = Int(bytes[6]) | (Int(bytes[7]) << 8)

    // 0x90 hover, 0x91 tip down, 0x92 side down, 0x93 both
    let tipDown = (status & 0x01) != 0
    let sideDown = (status & 0x02) != 0

    // Update calibration
    minX = min(minX, xRaw); maxX = max(maxX, xRaw)
    minY = min(minY, yRaw); maxY = max(maxY, yRaw)
    sampleCount += 1

    if pressure > 0 { maxPressureSeen = max(maxPressureSeen, pressure) }
    let p01 = Double(pressure) / Double(maxPressureSeen)

    // Map to screen (use safe defaults until learned)
    let useMinX = sampleCount > 50 ? minX : 0
    let useMaxX = sampleCount > 50 ? maxX : 10000
    let useMinY = sampleCount > 50 ? minY : 0
    let useMaxY = sampleCount > 50 ? maxY : 10000

    let mappedX = map(xRaw, useMinX, useMaxX, 0, screenW)
    let mappedY = map(yRaw, useMinY, useMaxY, 0, screenH)

    // Smoothing
    let downish = tipDown || sideDown || armedButton != nil || draggingButton != nil
    let alpha = downish ? ALPHA_DOWN : ALPHA_HOVER

    if !haveSmooth {
        smoothX = mappedX; smoothY = mappedY
        lastPostedX = mappedX; lastPostedY = mappedY
        haveSmooth = true
    } else {
        smoothX += alpha * (mappedX - smoothX)
        smoothY += alpha * (mappedY - smoothY)
    }

    // Decide which button is intended (right if side is down, else left if tip is down)
    let wantButton: ActiveButton? = sideDown ? .right : (tipDown ? .left : nil)

    // Movement event: only post if we moved beyond deadzone
    let dx = smoothX - lastPostedX
    let dy = smoothY - lastPostedY
    let movedEnough = (dx*dx + dy*dy) >= (DEADZONE_PX * DEADZONE_PX)

    // --- State machine ---

    // 1) If nothing is down: release any drag; also allow hover move
    if wantButton == nil {
        // End drag if we were dragging
        if let dragging = draggingButton {
            let cg = buttonToCG(dragging)
            if dragging == .left {
                post(.leftMouseUp, x: smoothX, y: smoothY, button: cg, pressure01: p01)
            } else {
                post(.rightMouseUp, x: smoothX, y: smoothY, button: cg, pressure01: p01)
            }
            draggingButton = nil
        } else if let armed = armedButton {
            // Armed but never started dragging -> treat as a click at release
            clickOnce(button: armed, x: smoothX, y: smoothY, pressure01: p01)
            armedButton = nil
        }

        // Hover move
        if movedEnough {
            post(.mouseMoved, x: smoothX, y: smoothY, button: .left, pressure01: p01)
            lastPostedX = smoothX; lastPostedY = smoothY
        }

        if PRINT_DEBUG { print(String(format: "HOVER x=%.1f y=%.1f p=%.2f", smoothX, smoothY, p01)) }
        return
    }

    // 2) Something is down (tip or side)
    // If button changed while down (e.g. you press side while tip) -> reset and re-arm cleanly
    if let armed = armedButton, armed != wantButton! {
        armedButton = wantButton
        armStartX = smoothX
        armStartY = smoothY
        if PRINT_DEBUG { print("Re-armed to \(wantButton!)") }
    }
    if let dragging = draggingButton, dragging != wantButton! {
        // Switch drag button: release old, arm new
        let cgOld = buttonToCG(dragging)
        if dragging == .left {
            post(.leftMouseUp, x: smoothX, y: smoothY, button: cgOld, pressure01: p01)
        } else {
            post(.rightMouseUp, x: smoothX, y: smoothY, button: cgOld, pressure01: p01)
        }
        draggingButton = nil
        armedButton = wantButton
        armStartX = smoothX
        armStartY = smoothY
    }

    // If we are dragging, send dragged events (not moved)
    if let dragging = draggingButton {
        if movedEnough {
            let cg = buttonToCG(dragging)
            if dragging == .left {
                post(.leftMouseDragged, x: smoothX, y: smoothY, button: cg, pressure01: p01)
            } else {
                post(.rightMouseDragged, x: smoothX, y: smoothY, button: cg, pressure01: p01)
            }
            lastPostedX = smoothX; lastPostedY = smoothY
        }
        return
    }

    // Not dragging yet: arm if needed
    if armedButton == nil {
        armedButton = wantButton
        armStartX = smoothX
        armStartY = smoothY
        if PRINT_DEBUG { print("Armed \(wantButton!)") }
        // Do NOT send mouseDown yet
        return
    }

    // Armed: if moved beyond threshold -> begin dragging (send mouseDown once)
    let adx = smoothX - armStartX
    let ady = smoothY - armStartY
    let dist2 = adx*adx + ady*ady

    let threshold = (armedButton == .right) ? RIGHT_DRAG_START_PX : DRAG_START_PX
    if dist2 >= (threshold * threshold) {
        let b = armedButton!
        let cg = buttonToCG(b)
        if b == .left {
            post(.leftMouseDown, x: armStartX, y: armStartY, button: cg, pressure01: p01)
            // also emit a first drag at current point for immediate response
            post(.leftMouseDragged, x: smoothX, y: smoothY, button: cg, pressure01: p01)
        } else {
            post(.rightMouseDown, x: armStartX, y: armStartY, button: cg, pressure01: p01)
            post(.rightMouseDragged, x: smoothX, y: smoothY, button: cg, pressure01: p01)
        }
        draggingButton = b
        armedButton = nil
        lastPostedX = smoothX; lastPostedY = smoothY
        if PRINT_DEBUG { print("Started dragging \(b)") }
        return
    }

    // Still armed and not beyond threshold:
    // We *can* optionally move cursor while armed (feels more natural),
    // but keep it stable to avoid accidental drags.
    if movedEnough {
        post(.mouseMoved, x: smoothX, y: smoothY, button: .left, pressure01: p01)
        lastPostedX = smoothX; lastPostedY = smoothY
    }
}

IOHIDDeviceRegisterInputReportCallback(device, &reportBuffer, reportLen, callback, nil)
IOHIDDeviceScheduleWithRunLoop(device, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue as CFString)

RunLoop.current.run()
SWIFT

swiftc main.swift -o hanvon-hid
./hanvon-hid
