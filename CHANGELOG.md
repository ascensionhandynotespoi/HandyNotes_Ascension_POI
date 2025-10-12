# Changelog - HandyNotes Ascension POI

## Version 2.1.1 (2025-10-11)

### Fixed

- **Critical taint issue resolved**: Removed StaticPopup_Show hooking that was causing taint errors and preventing item usage and resurrect buttons from working.
- **Secure UI compliance**: Eliminated button OnClick script hooking that was interfering with WoW's secure function system.
- **GetDiscoveredCount function scope**: Fixed "attempt to call global 'GetDiscoveredCount' (a nil value)" error by moving function definition before its first use.

### Changed

- **Auto-processing enabled by default**: Set `auto_process_on_popup = true` to ensure addon functionality without requiring unsafe button hooks.
- **Safer BOP detection**: Now uses frame monitoring exclusively instead of hooking secure functions, maintaining full functionality while preventing taint.

### Technical Details

- Removed `HookBOPConfirmation()` function that was replacing `StaticPopup_Show`.
- Removed button `SetScript("OnClick", ...)` hooks that were modifying secure UI elements.
- Users can still control auto-processing behavior via `/hnapoi autopopup on/off` commands.
- All BOP detection features continue to work safely without causing taint.

## Version 2.1.0 (2025-10-11)

### Added

- Location-based correction tracking for BOP confirmations, including per-character storage and exportable reports.
- Community discovery export now tracks total discovered objects and skips entries already flagged for correction.
- Updated Statistics & Discovery panel text with clearer English descriptions and new actions for correction exports.
- Unified login greeting showing `/hnapoi` usage plus counts for looted, discovered, and correction candidates.
- BOP auto-detection now suppresses chat noise on successful matches while highlighting unknown items with counts.
- Improved options window and export dialogs to stay above the interface layer consistently.

### Fixed

- Prevented the same coordinate from being recorded simultaneously as a discovery and a correction.
- Resolved runtime errors when reporting correction counts during popup handling.

## Version 2.0.0 (2025-10-11)

### ✨ New Features

#### Looted Objects System

- **Per-character tracking**: Each character maintains an individual looted list.
- **Right-click map icons**: Right-click any map icon to mark or unmark it as looted.
- **Contextual menu**: Quick menu showing the object name and toggle options.
- **Automatic persistence**: Looted status is saved automatically between sessions.

#### Display Options

- **Hide looted**: Option to completely hide nodes marked as looted.
- **Dim looted**: Optional transparent display for looted nodes.
- **Configurable transparency**: Slider to control transparency from 0.0 to 1.0.
- **Looted counter**: Displays how many objects you have looted.

#### Configuration Panel

New settings in the HandyNotes panel (`/handynotes` > Ascension POI):

**“Looted Objects” section:**

- `Hide looted objects` – Hide looted objects entirely.
- `Show looted objects dimmed` – Show looted objects with reduced alpha (only if hiding is disabled).
- `Looted objects transparency` – Adjust the dimmed transparency (default 0.3).
- `Looted objects: X` – Shows the current looted counter.
- `Reset all looted objects` – Button to clear the looted list.

### 🔧 Technical Improvements

#### Data Structure

```lua
-- New structure in SavedVariables
HandyNotesAscensionPOIDB = {
    char = {
        ["CharacterName-RealmName"] = {
            lootedNodes = {
                ["MapName"] = {
                    [coordinate] = true,
                    -- ...
                }
            }
        }
    }
}
```

#### New Functions

- `GetPlayerKey()` – Generates a unique key per character.
- `IsNodeLooted(mapFile, coord)` – Checks whether a node is looted.
- `MarkNodeAsLooted(mapFile, coord)` – Marks a node as looted.
- `UnmarkNodeAsLooted(mapFile, coord)` – Unmarks a node.
- `GetLootedCount()` – Returns the total looted count.
- `ResetAllLooted()` – Clears every looted entry.
- `APOIHandler:OnClick()` – Handles right-click interactions on map pins.

#### Major Changes

- **Improved filtering in `iter()`**: Verifies looted status before showing pins.
- **Dynamic transparency**: Icons can display different alpha levels depending on looted state.
- **Confirmation popup**: Added confirmation dialog when resetting looted objects.

### 🎮 Usage

1. **Mark as looted**: Right-click any icon → “Mark as looted”.
2. **Unmark**: Right-click a looted icon → “Unmark as looted”.
3. **Configure**: `/handynotes` → Plugins → Ascension POI → Looted Objects.
4. **Reset all**: In the options panel, click “Reset all looted objects”.

### 📝 Notes

- Data is stored per character (`Character-RealmName`).
- Saved to `SavedVariables/HandyNotesAscensionPOIDB.lua`.
- Looted states are NOT shared between characters.
- Display configuration IS shared via the profile system.

### ⚙️ Default Settings

- `hide_looted` = `true` (hide looted nodes by default).
- `looted_alpha` = `0.3` (30% transparency for dimmed nodes).
- `show_looted_dimmed` = `false` (dimmed display disabled by default).

---

## Version 1.0.0 (Original)

- Display lootable objects on the map.
- Filters by object type.
- Tooltips with item information.
- Icon scaling and transparency controls.
