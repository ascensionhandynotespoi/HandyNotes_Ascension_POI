# HandyNotes: Ascension POI

A HandyNotes plugin for World of Warcraft 3.3.5 (WotLK) that Worldforged RPG Items on the map. Works for Ascension WoW servers as they have the items.

<img width="1992" height="1112" alt="image" src="https://github.com/user-attachments/assets/65740db8-048a-40c0-902c-893c8774cf79" />


## Features

- Shows lootable ME's + Worldforged items on the map
- **NEW:** Track looted objects per character
  - **BOP Message Detection (RECOMMENDED):** Automatically detects when you loot objects through "bind on pickup" chat messages
  - **Proximity Detection (LEGACY):** Backup detection method using player position
  - Right-click on any icon to manually mark it as looted
  - Automatically hides looted objects (configurable)
  - Option to show looted objects with reduced transparency
  - View detailed list of all looted objects organized by zone
  - View total looted count in settings
  - Reset all looted objects for current character
  - Debug mode for troubleshooting detection issues
- Options to disable certain categories of items (type /handynotes and go to the plugins settings)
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

### Configuration

Type `/handynotes` and go to the Ascension POI plugin settings to configure:

**Auto-Detection Settings:**
- Enable Auto-Detection (master switch)
- BOP Message Detection (recommended - ON by default)
- Proximity Detection (legacy - OFF by default)  
- Debug Mode (for troubleshooting)

**Display Settings:**
- Hide looted objects completely
- Show looted objects with reduced transparency
- Adjust transparency level for looted objects

**Status & Management:**
- View total count of looted objects
- View detailed list of all looted objects organized by zone
- Reset all looted objects for the current character

### Auto-Detection Details

The addon now uses **two detection methods**:

#### 1. BOP Message Detection (RECOMMENDED)
- Monitors chat messages for "bind on pickup" notifications
- Patterns detected: "will bind it to you", "bind it to you", "looting"
- Extracts item name from the message and matches against database
- **Most accurate method** - only triggers when you actually loot the specific items
- Works across all zones without position requirements

#### 2. Proximity Detection (LEGACY)
- Monitors `LOOT_OPENED` and `LOOT_CLOSED` events
- Tracks your position when looting occurs
- Automatically marks nearby POI objects (within 50 yards) as looted
- **Backup method** - may have false positives

### Testing & Troubleshooting

Use these commands for testing and debugging:

- `/apoitest` - Show available test commands
- `/apoitest bop` - Test BOP message detection with sample message
- `/apoitest debug` - Toggle debug mode (shows detection process)
- `/apoitest status` - Show current detection settings and stats

### Notes

- Looted objects are tracked **per character**
- BOP detection works for all items that trigger "bind on pickup" messages
- Data is saved automatically and persists between sessions
- Each character has their own independent list of looted objects
- Manual marking is always available as backup
