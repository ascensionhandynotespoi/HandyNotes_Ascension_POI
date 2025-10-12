# HandyNotes: Ascension POI

> **Latest Update (v2.1.1):** Critical taint issues have been resolved! The addon no longer interferes with item usage or resurrect buttons. All BOP detection features continue to work safely.

> **Note:** This release introduces the looted tracking overhaul. Objects looted before installing this version need to be marked manually by right-clicking the map icon and choosing "Mark as looted".

A HandyNotes plugin for World of Warcraft 3.3.5 (WotLK) that Worldforged RPG Items on the map. Works for Ascension WoW servers as they have the items.

<img width="1992" height="1112" alt="image" src="https://github.com/user-attachments/assets/65740db8-048a-40c0-902c-893c8774cf79" />


## Recent Important Updates

### Version 2.1.1 - Security & Stability Fixes

- **🔒 Taint Issues Resolved:** Fixed critical taint problems that were preventing item usage and resurrect buttons from working
- **🛡️ Secure UI Compliance:** Removed unsafe function hooking that was interfering with WoW's security system
- **⚡ Improved Stability:** Fixed function scope errors and enhanced overall addon reliability
- **🔧 Auto-Processing:** BOP detection now uses auto-processing by default for safer operation (can be toggled with `/hnapoi autopopup on/off`)

All BOP detection and tracking features continue to work exactly as before, but now without causing any interference with game functionality.

## Features

- Shows lootable ME's + Worldforged items on the map
- **NEW:** Track looted objects per character
  - **BOP Message Detection (RECOMMENDED):** Automatically detects when you loot objects
  - **Proximity Detection (LEGACY):** Backup detection method using player position
  - Right-click on any icon to manually mark it as looted
  - Automatically hides looted objects (configurable)
  - Option to show looted objects with reduced transparency
  - View detailed list of all looted objects organized by zone
  - View total looted count in settings
  - Reset all looted objects for current character
  - Debug mode for troubleshooting detection issues
- **NEW:** Community discovery tracking
  - Automatically records BOP loot not present in the database (one entry per coordinate)
  - Export discoveries from the options panel and share them via GitHub issues
  - Chat message includes the running total of discovered objects
- **NEW:** Database correction reports
  - Matches by coordinates even when the database name differs
  - Stores correction candidates separately so they stay out of the discovery list
  - Export candidates for review and merge fixes back into database
- Unified login summary
- Options to disable certain categories of items
  - Can disable items that have no tooltip
  - Can disable items that are a Mystic Scroll
  - Can disable items that have a tooltip


## Installation

1. Make sure you have HandyNotes addon installed
2. Extract the zip file and rename it to `HandyNotes_Ascension_POI`
3. Copy the `HandyNotes_Ascension_POI` folder to your `World of Warcraft\Interface\AddOns\` directory
4. Restart World of Warcraft

**IMPORTANT** - MAKE SURE YOU RENAME THE FOLDER FROM `HandyNotes_Ascension_POI-master` to `HandyNotes_Ascension_POI` OR IT WILL NOT WORK

## Usage

### Marking Objects as Looted

- **BOP Message Detection:** Objects are automatically detected through "bind on pickup" chat messages (RECOMMENDED)
- **Proximity Detection:** Backup detection using player position (LEGACY)
- **Manual marking:** Right-click on any icon on the map to open the context menu
- Select "Mark as looted" to hide the object
- Select "Unmark as looted" to show it again

### Reporting Discoveries or Corrections

1. Open the addon options via `/hnapoi`.
2. Navigate to **Statistics & Discovery**.
3. Choose the relevant action (Export Discovered Objects or Export Correction Candidates).
4. Click **Select All** in the export window and copy the text.
5. Create a new issue at [GitHub Issues](https://github.com/zavahcodes/HandyNotes_Ascension_POI/issues).
6. Describe the context (zone, loot source, any anomalies) and paste the exported block.
7. Submit the issue so the data can be validated and merged into the main database.

### Configuration

Type `/hnapoi` and go to the Ascension POI plugin settings to configure:

**Auto-Detection Settings:**

- Enable Auto-Detection
  
**Display Settings:**

- Hide looted objects completely
- Show looted objects with reduced transparency
- Adjust transparency level for looted objects

**Status & Management:**

- View total count of looted objects
- View detailed list of all looted objects organized by zone
- Reset all looted objects for the current character
- View total discovered objects and correction candidates
- Export discovered objects in database-friendly format
- Export and clear correction candidates when inconsistencies appear

### Auto-Detection Details

The addon now uses multiple detection paths with enhanced security and stability:

#### 1. BOP Confirmation Detection (SAFE & SECURE)

- **Enhanced Security:** Uses safe frame monitoring instead of function hooking to prevent taint issues
- **Auto-Processing:** Automatically processes BOP confirmations when they appear (enabled by default)
- **User Control:** Can be toggled with `/hnapoi autopopup on/off` commands
- Extracts item names from popup text without interfering with secure UI elements
- Matches the extracted item name against the database
- If unknown, records a discovery with current coordinates
- If coordinates match another node but the name differs, stores a correction candidate instead
- No interference with item usage, resurrect buttons, or other game functionality

#### 2. BOP Message Detection (Fallback)

- Processes "bind on pickup" chat messages for compatibility with legacy events
- Useful on servers or clients where confirmation popups behave differently

#### 3. Proximity Detection (LEGACY)

- Monitors `LOOT_OPENED` / `LOOT_CLOSED`
- Checks for nearby POIs within range
- Only recommended if popup/message detection is unavailable

### Notes

- Looted objects are tracked **per character**
- BOP detection works for all items that trigger "bind on pickup" messages
- Data is saved automatically and persists between sessions
- Each character has their own independent list of looted objects
- Manual marking is always available as backup
- Discoveries and corrections are also stored per character and can be exported from the options panel
