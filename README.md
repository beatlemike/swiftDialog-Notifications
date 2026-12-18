<img src="swiftDialog%20Notifications%20Icon.png" alt="swiftDialog Notifications" width="128">

# swiftDialog Notifications
![platform][platform-Jamf-shield] ![language][language-zshell-shield] ![ui][ui-swiftDialog-shield]

**macOS** script for use in **Jamf** that shows a native notification through swiftDialog, with optional buttons and an optional check on whether the rest of the policy worked.

---

## Overview

| Script | Notification | Alert or Banner | Buttons | Policy Check | Quiet Skip |
|--------|--------------|-----------------|---------|--------------|------------|
| [swiftDialog Notifications](swiftDialog%20Notifications.zsh) | ✅ | ✅ | ✅ | ✅ | ✅ |

---

## Table of Contents

- [What It Does](#what-it-does)
- [Where It Looks](#where-it-looks)
- [How It Works](#how-it-works)
- [Usage](#usage)
- [Notes for Developers](#notes-for-developers)

---

## What It Does

- Shows a macOS notification with a title and message
- Uses the swiftDialog 3.1 alert or banner style
- Adds up to two buttons, each opening a URL or running a command
- Checks a pkg receipt or a flag file and adds "successful" or "failed" to the end of the message
- Skips quietly if swiftDialog isn't installed or nobody is logged in

---

## Where It Looks

**swiftDialog:**
```
/usr/local/bin/dialog
```

**Policy check sources:**
- Package receipts, through `pkgutil --pkg-info <package ID>`
- The flag file path given in Parameter 6 (deleted after it's checked)

**Log file:**
```
~/Library/Logs/ORG/swiftDialog Notifications <date>.log
```

---

## How It Works

1. **Quiet Check**
   - Gets the logged-in user and their home folder
   - Exits clean if swiftDialog is missing or nobody is logged in, so the policy doesn't fail

2. **Policy Check**
   - `rcpt:<package ID>` passes if the receipt was written in the last 5 minutes
   - `log:<full file path>` fails if the flag file exists, then deletes it
   - Blank or `-` skips the check and shows the message as-is
   - Adds "successful." or "failed." to the end of the message

3. **Build & Show Notification**
   - Starts with the style, title, and message
   - Only adds the buttons and actions that were filled in
   - Logs whether swiftDialog sent the notification

4. **Exit**
   - Always exits with 0 via `exitScript`, so a notification problem never fails the policy

---

## Usage

Intended to be deployed as a Jamf policy:

- Must be run as `root`
- Set the script's priority to **After** when using the policy check
- Requires swiftDialog 3.1.0 or later and a logged-in user
- The Notifications configuration profile must allow `au.csiro.dialog`, `au.csiro.dialog.notifier.banner`, and `au.csiro.dialog.notifier.alert`

**Parameters:**

| Parameter | Variable | Description | Default |
|-----------|----------|-------------|---------|
| 4 | `title` | Notification title (required) | |
| 5 | `message` | Notification message (required) | |
| 6 | `policy_check` | Blank or `-`, `rcpt:<package ID>`, or `log:<full file path>` | |
| 7 | `button1_text` | Button 1 text | |
| 8 | `button1_action` | Button 1 action, a URL or a shell command | |
| 9 | `button2_text` | Button 2 text | |
| 10 | `button2_action` | Button 2 action, a URL or a shell command | |
| 11 | `style` | `alert` or `banner` | `banner` |

**Button action examples:**

| Action | Opens |
|--------|-------|
| `https://its.example.com` | Web page |
| `jamfselfservice://content?entity=policy&id=123&action=view` | A Software Center policy |
| `x-apple.systempreferences:com.apple.Software-Update-Settings.extension` | Software Update settings |
| `open -a "Self Service"` | Software Center |

---

## Notes for Developers

- Write the message with the ending in mind, e.g. "Google Chrome install" becomes "Google Chrome install successful."
- Find package IDs with `pkgutil --pkgs` on a Mac computer that has the package installed
- `receipt_window`, `success_word`, and `fail_word` are set in Global Variables
- A button with no action just dismisses the notification
- Alerts stay on screen until clicked, banners slide away on their own, so use `alert` for anything with buttons

[platform-Jamf-shield]: https://img.shields.io/badge/platform-Jamf-blue
[language-zshell-shield]: https://img.shields.io/badge/language-zshell-green
[ui-swiftDialog-shield]: https://img.shields.io/badge/ui-swiftDialog-yellow