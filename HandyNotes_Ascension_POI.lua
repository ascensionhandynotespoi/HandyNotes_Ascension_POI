---------------------------------------------------------
-- Addon declaration
HandyNotes_AscensionPOI = LibStub("AceAddon-3.0"):NewAddon("HandyNotes_AscensionPOI", "AceEvent-3.0")
local APOI = HandyNotes_AscensionPOI

-- BOP Loot detection patterns
local BOP_LOOT_SUBSTRINGS = {
    "will bind it to you", -- main pattern - should match "Looting [item] will bind it to you."
    "bind it to you", -- fallback shorter pattern
    "binding", -- additional pattern for binding confirmation
}

---------------------------------------------------------
-- Our db upvalue and db defaults
local db
local APOILootedFrame
local defaults = {
    profile = {
        icon_scale = 1.0,
        icon_alpha = 1.0,
        show_coords = true,
        show_on_minimap = true,
        item_level_scaling = true,
        max_item_level = 60,
        show_unknown_items = true,
        show_mystic_scrolls = true,
        show_all_other = true,
        hide_looted = true,
        looted_alpha = 0.3,
        show_looted_dimmed = false,
        enable_auto_detection = true,
        enable_bop_detection = true,
        auto_process_on_popup = false,
    },
    char = {
        lootedNodes = {},
        discoveredNodes = {}, -- New objects discovered by this character
        correctionNodes = {}, -- Potential database corrections detected by this character
    }
}

---------------------------------------------------------
-- Localize some globals
local next = next
local GameTooltip = GameTooltip
local WorldMapTooltip = WorldMapTooltip

---------------------------------------------------------
-- Constants
local defaultIconTexture = "Interface\\Icons\\INV_Box_01"
local scrollIconTexture  = "Interface\\Icons\\INV_Scroll_03"
local LOCATION_TOLERANCE = 0.003 -- ~0.3% of map area; used to catch nearby nodes

local sqrt = math.sqrt
local GetCorrectionCount

---------------------------------------------------------
-- Helper Functions for Looted Nodes

local function GetPlayerKey()
    return UnitName("player") .. "-" .. GetRealmName()
end

local function GetLootedEntry(playerKey, mapFile, coord)
    if not db.lootedNodes[playerKey] then
        return nil
    end

    local mapLoot = db.lootedNodes[playerKey][mapFile]
    if not mapLoot then
        return nil
    end

    local entry = mapLoot[coord]
    if entry == nil then
        return nil
    end

    if type(entry) ~= "table" then
        entry = { looted = entry and true or false }
        mapLoot[coord] = entry
    end

    if entry.looted == nil then
        entry.looted = true
    end

    return entry
end

local function IsNodeLooted(mapFile, coord)
    local playerKey = GetPlayerKey()
    local entry = GetLootedEntry(playerKey, mapFile, coord)
    return entry and entry.looted == true
end

local function MarkNodeAsLooted(mapFile, coord)
    local playerKey = GetPlayerKey()
    if not db.lootedNodes[playerKey] then
        db.lootedNodes[playerKey] = {}
    end
    if not db.lootedNodes[playerKey][mapFile] then
        db.lootedNodes[playerKey][mapFile] = {}
    end
    db.lootedNodes[playerKey][mapFile][coord] = {
        looted = true,
        timestamp = time(),
    }
    APOI:SendMessage("HandyNotes_NotifyUpdate", "AscensionPOI")
    if APOILootedFrame and APOILootedFrame:IsShown() then
        APOILootedFrame:Refresh()
    end
end

local function UnmarkNodeAsLooted(mapFile, coord)
    local playerKey = GetPlayerKey()
    if db.lootedNodes[playerKey] and db.lootedNodes[playerKey][mapFile] then
        db.lootedNodes[playerKey][mapFile][coord] = nil
    end
    APOI:SendMessage("HandyNotes_NotifyUpdate", "AscensionPOI")
    if APOILootedFrame and APOILootedFrame:IsShown() then
        APOILootedFrame:Refresh()
    end
end

local function GetLootedCount()
    local playerKey = GetPlayerKey()
    local count = 0
    if db.lootedNodes[playerKey] then
        for mapFile, nodes in pairs(db.lootedNodes[playerKey]) do
            for coord, looted in pairs(nodes) do
                local entry = looted
                if type(entry) ~= "table" then
                    entry = GetLootedEntry(playerKey, mapFile, coord)
                end
                if entry and entry.looted then
                    count = count + 1
                end
            end
        end
    end
    return count
end

local function GetLootedList()
    local playerKey = GetPlayerKey()
    local list = {}
    if db.lootedNodes[playerKey] then
        for mapFile, nodes in pairs(db.lootedNodes[playerKey]) do
            for coord, looted in pairs(nodes) do
                local entry = looted
                if type(entry) ~= "table" then
                    entry = GetLootedEntry(playerKey, mapFile, coord)
                end

                if entry and entry.looted then
                    local poiEntry = AscensionPOI_Data[mapFile] and AscensionPOI_Data[mapFile][coord]
                    if poiEntry then
                        local x, y = HandyNotes:getXY(coord)
                        local name = poiEntry.name or "Unknown Item"
                        table.insert(list, {
                            name = name,
                            zone = mapFile,
                            coord = string.format("%.1f, %.1f", x*100, y*100),
                            itemId = poiEntry.itemId,
                            timestamp = entry.timestamp,
                        })
                    end
                end
            end
        end
    end
    table.sort(list, function(a, b) return a.zone < b.zone end)
    return list
end

local function NormalizeItemName(itemName)
    if not itemName then
        return nil
    end

    return itemName
        :gsub("|c%x%x%x%x%x%x%x%x", "")
        :gsub("|r", "")
        :gsub("|h", "")
        :gsub("%[", "")
        :gsub("%]", "")
end

local function FindObjectByName(itemName)
    -- Clean the item name (remove links, colors, brackets, etc.)
    local cleanName = NormalizeItemName(itemName)
    if not cleanName then
        return nil
    end
    
    -- Search through all zones for matching object names
    for mapFile, nodes in pairs(AscensionPOI_Data) do
        for coord, poiEntry in pairs(nodes) do
            if poiEntry.name then
                local poiName = poiEntry.name
                
                -- Try exact match first (case insensitive)
                if poiName:lower() == cleanName:lower() then
                    return mapFile, coord, poiEntry
                end
                
                -- Try partial match (name contains search or search contains name)
                if poiName:lower():find(cleanName:lower(), 1, true) or 
                   cleanName:lower():find(poiName:lower(), 1, true) then
                    return mapFile, coord, poiEntry
                end
                
                -- Try fuzzy match (remove common words and check)
                local simpleName = cleanName:gsub("'s", ""):gsub("the ", ""):gsub("old ", ""):gsub("ancient ", ""):gsub("forgotten ", "")
                local simplePoi = poiName:gsub("'s", ""):gsub("the ", ""):gsub("old ", ""):gsub("ancient ", ""):gsub("forgotten ", "")
                
                if simplePoi:lower():find(simpleName:lower(), 1, true) or 
                   simpleName:lower():find(simplePoi:lower(), 1, true) then
                    return mapFile, coord, poiEntry
                end
            end
        end
    end
    return nil
end

local AddDiscoveredObject
local AddCorrectionRecord

local function FindExistingNodeNearLocation(primaryMapKey, fallbackMapKey, x, y)
    if not (x and y) then
        return nil
    end

    local bestMapKey
    local bestCoord
    local bestEntry
    local bestDistance

    local function scanMap(mapKey)
        if not mapKey then
            return
        end

        local nodes = AscensionPOI_Data[mapKey]
        if not nodes then
            return
        end

        for coord, entry in pairs(nodes) do
            local nodeX, nodeY = HandyNotes:getXY(coord)
            if nodeX and nodeY then
                local dx = nodeX - x
                local dy = nodeY - y
                local distance = sqrt((dx * dx) + (dy * dy))
                if distance <= LOCATION_TOLERANCE and (not bestDistance or distance < bestDistance) then
                    bestDistance = distance
                    bestMapKey = mapKey
                    bestCoord = coord
                    bestEntry = entry
                end
            end
        end
    end

    scanMap(primaryMapKey)

    if not bestCoord then
        scanMap(fallbackMapKey)
    end

    if bestCoord then
        return bestMapKey, bestCoord, bestEntry
    end

    return nil
end

local function HandleBOPItemDetection(itemName)
    if not itemName then
        return
    end

    if not db.enable_auto_detection or not db.enable_bop_detection then
        return
    end

    local mapFile, coord, poiEntry = FindObjectByName(itemName)
    if mapFile and coord then
        if IsNodeLooted(mapFile, coord) then
            return
        end

        MarkNodeAsLooted(mapFile, coord)
        if poiEntry and poiEntry.name then
            print("|cff00ff00HandyNotes Ascension POI:|r Auto-detected BOP loot for " .. poiEntry.name .. " in " .. mapFile)
        else
            print("|cff00ff00HandyNotes Ascension POI:|r Auto-detected BOP loot in " .. mapFile)
        end
        return
    end

    local currentMap = GetCurrentMapZone and GetCurrentMapZone()
    if not currentMap then
        print("|cffffcc00HandyNotes Ascension POI:|r Could not determine your current map to register the object.")
        return
    end

    local x, y = GetPlayerMapPosition("player")
    if not (x and y and x > 0 and y > 0) then
        print("|cffffcc00HandyNotes Ascension POI:|r Could not determine your position to register the object.")
        return
    end

    local currentZoneName = GetMapInfo and GetMapInfo()
    local matchedMapKey, matchedCoord, matchedEntry = FindExistingNodeNearLocation(currentMap, currentZoneName, x, y)
    if matchedMapKey and matchedCoord and matchedEntry then
        local existingName = matchedEntry
        if type(existingName) == "table" then
            existingName = matchedEntry.name or "Unknown object"
        end

        if not IsNodeLooted(matchedMapKey, matchedCoord) then
            MarkNodeAsLooted(matchedMapKey, matchedCoord)
        end

        local cleanedNewName = NormalizeItemName(itemName)
        local cleanedExistingName = NormalizeItemName(existingName)

        if cleanedExistingName and cleanedNewName and cleanedExistingName:lower() ~= cleanedNewName:lower() then
            AddCorrectionRecord(itemName, matchedMapKey, matchedCoord, matchedEntry, x, y)
            local correctionsStored = GetCorrectionCount()
            print("|cffff8800HandyNotes Ascension POI:|r Detected a mismatched database entry for '" .. itemName .. "'. A correction report was stored. Total pending corrections: " .. correctionsStored)
        else
            print("|cff00ff00HandyNotes Ascension POI:|r Matched existing object '" .. (existingName or "Unknown object") .. "' by location and marked it as looted.")
        end

        return
    end

    if AddDiscoveredObject(itemName, currentMap, x, y) then
        print("|cff00ff00HandyNotes Ascension POI:|r Registered '" .. itemName .. "' as a discovered object at your location.")
    end
end

local function ProcessBOPMessage(message)
    -- ONLY process messages that are actual BOP confirmation dialogs
    -- These are the messages that appear when you're about to loot a BOP item
    local messageUpper = message:upper()
    local isBOPConfirmation = false
    
    -- Check for specific BOP confirmation patterns ONLY
    if messageUpper:find("WILL BIND IT TO YOU", 1, true) then
        isBOPConfirmation = true
    elseif messageUpper:find("BIND IT TO YOU", 1, true) and messageUpper:find("LOOTING", 1, true) then
        isBOPConfirmation = true
    end
    
    -- IGNORE all other messages including "You receive loot:" which is just normal loot
    if not isBOPConfirmation then 
        return 
    end
    
    -- Extract item name from BOP confirmation message
    local itemName = nil
    
    -- Try pattern: "Looting [ItemName] will bind it to you."
    itemName = message:match("Looting (%[.-%]) will bind")
    if not itemName then
        -- Try pattern: "Looting ItemName will bind it to you."
        itemName = message:match("Looting ([^%s]+[^%.]*) will bind")
    end
    if not itemName then
        -- Try pattern: "[ItemName] will bind it to you."
        itemName = message:match("(%[.-%]) will bind")
    end
    if not itemName then
        -- Try to extract any item link
        itemName = message:match("|h%[(.-)%]|h")
    end
    
    if itemName then
        HandleBOPItemDetection(itemName)
    end
end

local function ResetAllLooted()
    local playerKey = GetPlayerKey()
    if db.lootedNodes[playerKey] then
        db.lootedNodes[playerKey] = {}
        APOI:SendMessage("HandyNotes_NotifyUpdate", "AscensionPOI")
        print("|cff00ff00HandyNotes Ascension POI:|r All looted objects have been reset.")
        if APOILootedFrame and APOILootedFrame:IsShown() then
            APOILootedFrame:Refresh()
        end
    end
end

-- Function to add discovered object to alternative database
AddDiscoveredObject = function(itemName, mapFile, x, y)
    if not itemName or not mapFile or not x or not y then
        return false
    end
    
    local coord = HandyNotes:getCoord(x, y)
    
    -- Get the actual zone name from the game to use as key (matching Data.lua format)
    local zoneName = GetMapInfo()
    if not zoneName or zoneName == "" then
        zoneName = "Zone_" .. tostring(mapFile)
    end
    
    -- Initialize structures if needed
    if not db.discoveredNodes then
        db.discoveredNodes = {}
    end
    
    -- Use zoneName as key instead of mapFile to match Data.lua format
    if not db.discoveredNodes[zoneName] then
        db.discoveredNodes[zoneName] = {}
    end
    
    -- Add the discovered object
    local timestamp = date("%Y-%m-%d %H:%M:%S")
    local playerName = UnitName("player")
    local realmName = GetRealmName()
    
    db.discoveredNodes[zoneName][coord] = {
        name = itemName,
        itemId = 0, -- Unknown item ID
        discoveredBy = playerName .. "-" .. realmName,
        discoveredAt = timestamp,
        x = x,
        y = y,
    }
    
    return true
end

-- Function to record potential database corrections for existing nodes
AddCorrectionRecord = function(detectedName, mapKey, coord, existingEntry, x, y)
    if not (detectedName and mapKey and coord and existingEntry) then
        return false
    end

    local zoneName = GetMapInfo()
    if not zoneName or zoneName == "" then
        zoneName = "Zone_" .. tostring(mapKey)
    end

    if not db.correctionNodes then
        db.correctionNodes = {}
    end

    if not db.correctionNodes[zoneName] then
        db.correctionNodes[zoneName] = {}
    end

    local timestamp = date("%Y-%m-%d %H:%M:%S")
    local playerName = UnitName("player")
    local realmName = GetRealmName()

    local existingName = existingEntry
    local existingItemId = 0
    if type(existingEntry) == "table" then
        existingName = existingEntry.name or existingEntry
        existingItemId = existingEntry.itemId or 0
    end

    db.correctionNodes[zoneName][coord] = {
        existingName = existingName or "Unknown object",
        detectedName = detectedName,
        itemId = existingItemId,
        discoveredBy = playerName .. "-" .. realmName,
        detectedAt = timestamp,
        mapKey = mapKey,
        x = x,
        y = y,
    }

    return true
end

-- Function to export discovered objects as text
local function ExportDiscoveredObjects()
    if not db.discoveredNodes then
        return "-- No discovered objects to export\n"
    end
    
    local export = "-- HandyNotes Ascension POI - Discovered Objects Export\n"
    export = export .. "-- Generated on: " .. date("%Y-%m-%d %H:%M:%S") .. "\n"
    export = export .. "-- Format compatible with Data.lua for easy importing\n"
    export = export .. "-- Please open and create a new issue in:\n"
    export = export .. "-- https://github.com/zavahcodes/HandyNotes_Ascension_POI/issues\n"
    export = export .. "-- Include the text below in the issue description so it can be merged into the addon database\n"
    export = export .. "-- Copy and paste the zone sections into your Data.lua file\n\n"
    
    local count = 0
    
    for zoneName, nodes in pairs(db.discoveredNodes) do
        if next(nodes) then -- Only include zones with objects
            -- zoneName is already the key (e.g., "Durotar"), matching Data.lua format
            export = export .. string.format('    ["%s"] = { -- %s\n', zoneName, zoneName)
            
            -- Sort coordinates for consistent output
            local sortedCoords = {}
            for coord in pairs(nodes) do
                table.insert(sortedCoords, coord)
            end
            table.sort(sortedCoords)
            
            for _, coord in ipairs(sortedCoords) do
                local objData = nodes[coord]
                -- Escape single quotes in item names
                local escapedName = objData.name:gsub("'", "\\'")
                export = export .. string.format('        [%s] = { itemId = %d, name = "%s" },\n', 
                    coord, objData.itemId or 0, escapedName)
                count = count + 1
            end
            export = export .. "    },\n\n"
        end
    end
    
    export = export .. "-- Total discovered objects: " .. count .. "\n"
    export = export .. "-- To import: Copy the zone sections above and paste them into your Data.lua file\n"
    return export
end

-- Function to get discovered objects count
local function GetDiscoveredCount()
    if not db.discoveredNodes then
        return 0
    end
    
    local count = 0
    for mapFile, nodes in pairs(db.discoveredNodes) do
        for coord, objData in pairs(nodes) do
            count = count + 1
        end
    end
    return count
end

local function BuildLootedObjectsReport()
    local lootedList = GetLootedList()
    if #lootedList == 0 then
        return "-- No objects looted yet --"
    end

    local lines = {}
    table.insert(lines, "HandyNotes Ascension POI - Looted Objects")
    table.insert(lines, "Generated on: " .. date("%Y-%m-%d %H:%M:%S"))
    table.insert(lines, "Total looted objects: " .. #lootedList)
    table.insert(lines, "")

    local currentZone = ""
    for _, entry in ipairs(lootedList) do
        if entry.zone ~= currentZone then
            currentZone = entry.zone
            table.insert(lines, string.format("%s:", currentZone))
        end
        local timestampText = entry.timestamp and date("%Y-%m-%d %H:%M:%S", entry.timestamp) or "Unknown time"
        table.insert(lines, string.format("  - %s (%s) [%s]", entry.name, entry.coord, timestampText))
    end

    return table.concat(lines, "\n")
end

local function CreateLootedRow(parent)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(48)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(36, 36)
    icon:SetPoint("LEFT", row, "LEFT", 6, 0)
    row.icon = icon

    local nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    nameText:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -2)
    nameText:SetPoint("RIGHT", row, "RIGHT", -10, 0)
    nameText:SetJustifyH("LEFT")
    nameText:SetText("")
    row.nameText = nameText

    local subText = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    subText:SetPoint("TOPLEFT", nameText, "BOTTOMLEFT", 0, -4)
    subText:SetPoint("RIGHT", row, "RIGHT", -10, 0)
    subText:SetJustifyH("LEFT")
    subText:SetText("")
    subText:SetSpacing(2)
    row.subText = subText

    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.itemId then
            GameTooltip:SetItemByID(self.itemId)
        end
        if not GameTooltip:IsShown() then
            GameTooltip:SetText(self.displayName or self.name or "Unknown object")
            if self.zone and self.coord then
                GameTooltip:AddLine(string.format("%s (%s)", self.zone, self.coord), 0.8, 0.8, 0.8)
            end
            GameTooltip:Show()
        end
    end)

    row:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    return row
end

-- Function to export correction candidates as text
local function ExportCorrectionCandidates()
    if not db.correctionNodes then
        return "-- No correction candidates to export\n"
    end

    local export = "-- HandyNotes Ascension POI - Correction Candidates Export\n"
    export = export .. "-- Generated on: " .. date("%Y-%m-%d %H:%M:%S") .. "\n"
    export = export .. "-- These entries highlight database nodes that may be misnamed.\n"
    export = export .. "-- Please review and adjust the names in Data.lua accordingly.\n"
    export = export .. "-- Report them via https://github.com/zavahcodes/HandyNotes_Ascension_POI/issues\n\n"

    local count = 0

    for zoneName, nodes in pairs(db.correctionNodes) do
        if next(nodes) then
            export = export .. string.format('    ["%s"] = { -- %s\n', zoneName, zoneName)

            local sortedCoords = {}
            for coord in pairs(nodes) do
                table.insert(sortedCoords, coord)
            end
            table.sort(sortedCoords)

            for _, coord in ipairs(sortedCoords) do
                local entry = nodes[coord]
                local escapedExisting = entry.existingName:gsub("'", "\\'")
                local escapedDetected = entry.detectedName:gsub("'", "\\'")
                export = export .. string.format('        [%s] = { itemId = %d, existing = "%s", detected = "%s" },\n',
                    coord, entry.itemId or 0, escapedExisting, escapedDetected)
                count = count + 1
            end

            export = export .. "    },\n\n"
        end
    end

    export = export .. "-- Total correction candidates: " .. count .. "\n"
    export = export .. "-- Use the detected names to update mismatched entries in Data.lua\n"
    return export
end

GetCorrectionCount = function()
    if not db.correctionNodes then
        return 0
    end

    local count = 0
    for _, nodes in pairs(db.correctionNodes) do
        for _ in pairs(nodes) do
            count = count + 1
        end
    end
    return count
end

local function UpdateLootedObjectsWindow(frame)
    if not frame then return end

    local lootedList = GetLootedList()
    local rows = frame.rows
    local rowHeight = 58
    local totalHeight = 0

    frame.content:SetWidth(frame.scrollFrame:GetWidth())

    for index, entry in ipairs(lootedList) do
        local row = rows[index]
        if not row then
            row = CreateLootedRow(frame.content)
            rows[index] = row
        end

        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", frame.content, "TOPLEFT", 0, -((index - 1) * rowHeight))
        row:SetPoint("TOPRIGHT", frame.content, "TOPRIGHT", -6, -((index - 1) * rowHeight))
        row:Show()

        row.itemId = entry.itemId
        row.name = entry.name
        row.zone = entry.zone
        row.coord = entry.coord

        local iconTexture = entry.itemId and GetItemIcon(entry.itemId)
        if not iconTexture then
            iconTexture = 134400 -- generic bag icon
        end
        row.icon:SetTexture(iconTexture)

        local itemName, _, itemQuality = nil, nil, nil
        if entry.itemId then
            itemName, _, itemQuality = GetItemInfo(entry.itemId)
        end

        local displayName = itemName or entry.name or "Unknown object"
        if itemQuality then
            local colorCode = select(4, GetItemQualityColor(itemQuality))
            if colorCode then
                displayName = string.format("%s%s|r", colorCode, displayName)
            end
        else
            displayName = string.format("|cffffffff%s|r", displayName)
        end

        row.displayName = displayName
        row.nameText:SetText(displayName)

        local timestampText
        if entry.timestamp then
            timestampText = date("%Y-%m-%d %H:%M:%S", entry.timestamp)
        else
            timestampText = "Loot time unknown"
        end

        row.subText:SetText(string.format("|cffaaaaaa%s (%s)|r\n|cff777777Looted: %s|r",
            entry.zone or "Unknown zone",
            entry.coord or "?",
            timestampText))

        totalHeight = totalHeight + rowHeight
    end

    for index = #lootedList + 1, #rows do
        rows[index]:Hide()
    end

    if totalHeight == 0 then
        frame.emptyText:Show()
        totalHeight = math.max(frame.scrollFrame:GetHeight(), 1)
    else
        frame.emptyText:Hide()
    end

    frame.content:SetHeight(math.max(totalHeight, 1))
end

local function EnsureLootedObjectsWindow()
    if APOILootedFrame then
        return APOILootedFrame
    end

    local frame = CreateFrame("Frame", "APOILootedFrame", UIParent)
    frame:SetSize(420, 520)
    frame:SetPoint("CENTER")
    frame:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 }
    })
    frame:SetFrameStrata("TOOLTIP")
    frame:SetToplevel(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetClampedToScreen(true)
    frame:Hide()

    frame.titleText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.titleText:SetPoint("TOP", frame, "TOP", 0, -16)
    frame.titleText:SetText("Looted Objects")

    local closeButton = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    closeButton:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -5, -5)

    local scrollFrame = CreateFrame("ScrollFrame", "APOILootedScrollFrame", frame, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -42)
    scrollFrame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -38, 20)

    local content = CreateFrame("Frame", nil, scrollFrame)
    content:SetSize(scrollFrame:GetWidth(), scrollFrame:GetHeight())
    scrollFrame:SetScrollChild(content)

    local emptyText = content:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    emptyText:SetPoint("TOP", content, "TOP", 0, -10)
    emptyText:SetText("No looted objects recorded yet.")

    frame.scrollFrame = scrollFrame
    frame.content = content
    frame.emptyText = emptyText
    frame.rows = {}

    scrollFrame:HookScript("OnSizeChanged", function()
        content:SetWidth(scrollFrame:GetWidth())
        UpdateLootedObjectsWindow(frame)
    end)

    frame:SetScript("OnHide", function()
        GameTooltip:Hide()
    end)

    frame:SetScript("OnShow", function(self)
        self:Raise()
        if InterfaceOptionsFrame then
            local targetLevel = InterfaceOptionsFrame:GetFrameLevel() + 10
            if self:GetFrameLevel() <= targetLevel then
                self:SetFrameLevel(targetLevel)
            end
        end
    end)

    frame:SetScript("OnEvent", function(self, event, itemId)
        if event == "GET_ITEM_INFO_RECEIVED" and self:IsShown() then
            UpdateLootedObjectsWindow(self)
        end
    end)
    frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")

    frame.Refresh = function(self)
        UpdateLootedObjectsWindow(self)
    end

    APOILootedFrame = frame
    return frame
end

local function ShowLootedObjectsWindow()
    local frame = EnsureLootedObjectsWindow()
    frame:Refresh()
    frame:Show()
end

-- Function to show export window with copyable text
local function ShowExportWindow(exportText, titleText, instructionText, infoFooterText)
    local defaultTitle = "HandyNotes Ascension POI - Export Discovered Objects"
    local defaultInstruction = "Select all text (Ctrl+A) and copy (Ctrl+C):"
    local defaultInfoText = "Share this text with other players or addon developers to contribute!"
    -- Create the main frame if it doesn't exist
    if not APOIExportFrame then
        local frame = CreateFrame("Frame", "APOIExportFrame", UIParent)
        frame:SetSize(600, 400)
        frame:SetPoint("CENTER")
        frame:SetBackdrop({
            bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
            tile = true, tileSize = 32, edgeSize = 32,
            insets = { left = 11, right = 12, top = 12, bottom = 11 }
        })
        frame:SetBackdropColor(0, 0, 0, 1)
        frame:EnableMouse(true)
        frame:SetMovable(true)
        frame:RegisterForDrag("LeftButton")
        frame:SetScript("OnDragStart", frame.StartMoving)
        frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
        frame:SetFrameStrata("TOOLTIP")
        frame:SetToplevel(true)
        frame:SetScript("OnShow", function(self)
            self:Raise()
            if InterfaceOptionsFrame then
                local targetLevel = InterfaceOptionsFrame:GetFrameLevel() + 10
                if self:GetFrameLevel() <= targetLevel then
                    self:SetFrameLevel(targetLevel)
                end
            end
        end)
        
        -- Title
    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", frame, "TOP", 0, -15)
    title:SetTextColor(1, 0.82, 0)
    frame.titleText = title
        
        -- Instruction text
    local instruction = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    instruction:SetPoint("TOP", title, "BOTTOM", 0, -10)
    instruction:SetTextColor(1, 1, 1)
    frame.instructionText = instruction
        
        -- Scroll frame for the edit box
        local scrollFrame = CreateFrame("ScrollFrame", "APOIExportScrollFrame", frame, "UIPanelScrollFrameTemplate")
        scrollFrame:SetPoint("TOPLEFT", instruction, "BOTTOMLEFT", 15, -15)
        scrollFrame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -40, 45)
        
        -- Edit box for the text
        local editBox = CreateFrame("EditBox", "APOIExportEditBox", scrollFrame)
        editBox:SetMultiLine(true)
        editBox:SetAutoFocus(false)
        editBox:SetFontObject("ChatFontNormal")
        editBox:SetScript("OnEscapePressed", function() frame:Hide() end)
        editBox:SetScript("OnEnterPressed", function() end)
        editBox:SetTextColor(1, 1, 1)
        editBox:SetJustifyH("LEFT")
        editBox:SetJustifyV("TOP")
        editBox:ClearAllPoints()
        editBox:SetPoint("TOPLEFT", scrollFrame, "TOPLEFT", 6, -6)
        editBox:SetTextInsets(0, 0, 0, 0)
        editBox:SetWidth(scrollFrame:GetWidth() - 24)
        editBox:SetHeight(scrollFrame:GetHeight())

        local function UpdateExportEditBoxLayout()
            local width = scrollFrame:GetWidth() - 24
            if width < 50 then width = 50 end
            editBox:SetWidth(width)

            local _, lineHeight = editBox:GetFont()
            if not lineHeight or lineHeight <= 0 then
                lineHeight = 14
            end
            local text = editBox:GetText() or ""
            local lineCount = 1
            for _ in text:gmatch("\n") do
                lineCount = lineCount + 1
            end
            editBox:SetHeight((lineCount * lineHeight) + 20)
        end

        editBox.UpdateExportLayout = UpdateExportEditBoxLayout
        editBox:SetScript("OnTextChanged", function(self)
            self:UpdateExportLayout()
        end)
        scrollFrame:HookScript("OnSizeChanged", function()
            editBox:UpdateExportLayout()
        end)
        editBox:UpdateExportLayout()
        
        scrollFrame:SetScrollChild(editBox)
        frame.editBox = editBox
        
        -- Close button
        local closeButton = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
        closeButton:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -5, -5)
        
        -- Copy All button
        local copyButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        copyButton:SetSize(100, 22)
        copyButton:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -15, 15)
        copyButton:SetText("Select All")
        copyButton:SetScript("OnClick", function()
            editBox:SetFocus()
            editBox:HighlightText()
        end)
        
        -- Close button (text)
        local closeTextButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        closeTextButton:SetSize(60, 22)
        closeTextButton:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 15, 15)
        closeTextButton:SetText("Close")
        closeTextButton:SetScript("OnClick", function()
            frame:Hide()
        end)
        
        -- Info text
        local infoText = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        infoText:SetPoint("BOTTOM", frame, "BOTTOM", 0, 50)
        infoText:SetTextColor(0.7, 0.7, 0.7)
        frame.infoText = infoText
        
        APOIExportFrame = frame
    end

    -- Update dynamic texts
    local frame = APOIExportFrame
    frame.titleText:SetText(titleText or defaultTitle)
    frame.instructionText:SetText(instructionText or defaultInstruction)
    frame.infoText:SetText(infoFooterText or defaultInfoText)
    
    -- Set the text and show the window
    frame.editBox:SetText(exportText)
    frame.editBox:SetCursorPosition(0)
    frame:Show()
    
    -- Auto-select all text for easy copying
    C_Timer.After(0.1, function()
        if frame:IsVisible() then
            frame.editBox:SetFocus()
            frame.editBox:HighlightText()
        end
    end)
end

-- Event Handlers for Auto-Detection

-- Hook into the BOP confirmation popup
local function HookBOPConfirmation()
    -- Hook the StaticPopup_Show function to detect BOP confirmations
    local originalStaticPopupShow = StaticPopup_Show
    StaticPopup_Show = function(which, text_arg1, text_arg2, data, ...)
        -- Call original function first
        local result = originalStaticPopupShow(which, text_arg1, text_arg2, data, ...)
        
        -- Check if this is a BOP confirmation popup for LOOT (not transmog)
        if which and which == "LOOT_BIND" then
            -- Store the item info but don't mark as looted yet - wait for confirmation
            local itemName = nil
            if text_arg1 then
                itemName = text_arg1:match("%[(.-)%]") or text_arg1
            end
            
            -- Only process if it's a real loot confirmation (not transmog/appearance)
            local isLootConfirmation = false
            if text_arg1 then
                local textLower = text_arg1:lower()
                -- EXCLUDE transmog/appearance confirmations
                if not textLower:find("appearance", 1, true) and 
                   not textLower:find("transmog", 1, true) and
                   not textLower:find("soulbind", 1, true) and
                   not textLower:find("collect", 1, true) then
                    -- INCLUDE actual loot confirmations
                    if textLower:find("will bind it to you", 1, true) or
                       textLower:find("looting", 1, true) or
                       textLower:find("pick up", 1, true) then
                        isLootConfirmation = true
                    end
                end
            end
            
            if itemName and isLootConfirmation and db.enable_auto_detection and db.enable_bop_detection then
                if result then
                    if db.auto_process_on_popup then
                        result.apoiDetected = true
                        result.apoiItemName = itemName
                        result.apoiProcessed = false

                        if result.button1 and not result.button1.apoiHooked then
                            local popupFrame = result
                            local button = result.button1
                            local originalOnClick = button:GetScript("OnClick")
                            button:SetScript("OnClick", function(self)
                                if originalOnClick then
                                    originalOnClick(self)
                                end

                                if not popupFrame or not popupFrame.apoiItemName then
                                    return
                                end

                                if popupFrame.apoiProcessed then
                                    return
                                end

                                HandleBOPItemDetection(popupFrame.apoiItemName)
                                popupFrame.apoiProcessed = true
                            end)
                            button.apoiHooked = true
                        end

                        HandleBOPItemDetection(itemName)
                        result.apoiProcessed = true
                    else
                        -- Let the popup monitor manage button handling when auto-processing is off
                        result.apoiItemName = nil
                        result.apoiProcessed = nil
                        result.apoiDetected = nil
                    end
                end
            elseif result then
                result.apoiItemName = nil
                result.apoiProcessed = nil
                result.apoiDetected = nil
            end
        end
        
        return result
    end
end

-- Alternative approach: Monitor StaticPopup frames
local function MonitorBOPPopups()
    local frame = CreateFrame("Frame")
    frame:SetScript("OnUpdate", function(self, elapsed)
        if not db.enable_auto_detection or not db.enable_bop_detection then
            return
        end
        
        -- Check all StaticPopup frames
        for i = 1, 4 do
            local popup = _G["StaticPopup"..i]
            if popup and popup:IsVisible() then
                local text = popup.text and popup.text:GetText()
                if text then
                    -- Only process SPECIFIC BOP loot confirmation messages
                    -- EXCLUDE transmog popups and other non-loot confirmations
                    local isLootBOPPopup = false
                    
                    -- Check for actual BOP loot patterns (not transmog/appearance)
                    if text:find("bind", 1, true) and text:find("you", 1, true) then
                        -- EXCLUDE transmog/appearance collection popups
                        if not text:find("appearance", 1, true) and 
                           not text:find("transmog", 1, true) and
                           not text:find("soulbind", 1, true) and
                           not text:find("collect", 1, true) and
                           not text:find("cannot be undone", 1, true) then
                            
                            -- INCLUDE only actual BOP loot confirmations
                            if text:find("will bind it to you", 1, true) or
                               text:find("looting", 1, true) or
                               text:find("pick up", 1, true) then
                                isLootBOPPopup = true
                            end
                        end
                    end
                    
                    if isLootBOPPopup then
                        local itemName = text:match("%[(.-)%]")

                        if not itemName then
                            itemName = text:match("Looting (.+) will bind")
                            if itemName then
                                itemName = itemName:gsub(" it$", ""):gsub(" to$", ""):gsub(" you$", "")
                            end
                        end

                        if itemName then
                            popup.apoiItemName = itemName

                            if not popup.apoiDetected then
                                popup.apoiDetected = true
                                popup.apoiProcessed = popup.apoiProcessed or false
                            end

                            if db.auto_process_on_popup then
                                if not popup.apoiProcessed then
                                    HandleBOPItemDetection(itemName)
                                    popup.apoiProcessed = true
                                end
                            else
                                if popup.button1 and not popup.button1.apoiHooked then
                                    popup.button1.apoiHooked = true
                                    local button = popup.button1
                                    local popupFrame = popup
                                    local originalOnClick = button:GetScript("OnClick")
                                    button:SetScript("OnClick", function(self)
                                        if originalOnClick then
                                            originalOnClick(self)
                                        end

                                        if not popupFrame.apoiItemName then
                                            return
                                        end

                                        if popupFrame.apoiProcessed then
                                            return
                                        end

                                        HandleBOPItemDetection(popupFrame.apoiItemName)
                                        popupFrame.apoiProcessed = true
                                    end)
                                end
                            end
                        end
                    elseif text:find("bind", 1, true) then
                        popup.apoiIgnoreLogged = nil
                    end
                end
            else
                -- Reset flags when popup is hidden
                if popup then
                    popup.apoiDetected = nil
                    popup.apoiItemName = nil
                    popup.apoiProcessed = nil
                    popup.apoiIgnoreLogged = nil
                    if popup.button1 then
                        popup.button1.apoiHooked = nil
                    end
                end
            end
        end
    end)
end

-- Chat message filtering for BOP detection (DEPRECATED - popups don't use chat)
local function ChatFilter(self, event, message, ...)
    -- This is kept for compatibility but BOP confirmations don't appear in chat
    return false -- Don't filter the message, just process it
end

---------------------------------------------------------
-- Plugin Handlers to HandyNotes

local APOIHandler = {}

do
    local emptyTbl = {}

    local function iter(t, prestate)
        if not t then return end
        local state, value = next(t, prestate)
        while state do
            local poiEntry = t[state]
            local shouldShow = false
            local iconTexture = defaultIconTexture
            local iconAlpha = db.icon_alpha

            if poiEntry then
                local poiName = poiEntry.name or poiEntry
                local itemId  = poiEntry.itemId or 0
                local isLooted = IsNodeLooted(APOIHandler.currentMapFile, state)

                if poiName and string.find(poiName, "Mystic Scroll") then
                    shouldShow  = db.show_mystic_scrolls
                    iconTexture = scrollIconTexture
                elseif itemId == 0 then
                    shouldShow  = db.show_unknown_items
                    iconTexture = defaultIconTexture
                elseif itemId > 0 then
                    shouldShow  = db.show_all_other
                    local itemIcon = GetItemIcon(itemId)
                    if itemIcon then iconTexture = itemIcon end
                end

                -- Check if looted
                if isLooted then
                    if db.hide_looted then
                        shouldShow = false
                    elseif db.show_looted_dimmed then
                        iconAlpha = db.looted_alpha
                    end
                end

                if shouldShow then
                    return state, nil, iconTexture, db.icon_scale, iconAlpha
                end
            end

            state, value = next(t, state)
        end
    end

    function APOIHandler:GetNodes(mapFile, minimap)
        APOIHandler.currentMapFile = mapFile
        if minimap then
            if not db.show_on_minimap then
                return next, emptyTbl, nil
            end
            return iter, AscensionPOI_Data[mapFile] or emptyTbl, nil
        else
            return iter, AscensionPOI_Data[mapFile] or emptyTbl, nil
        end
    end
end

---------------------------------------------------------
-- Tooltip refresh system (compatible with 3.3.5)
local APOI_TempTooltip = CreateFrame("GameTooltip", "APOI_TempTooltip", UIParent, "GameTooltipTemplate")
APOI_TempTooltip:SetOwner(UIParent, "ANCHOR_NONE")

-- Store context
APOIHandler.lastSelf = nil
APOIHandler.lastMapFile = nil
APOIHandler.lastCoord = nil
APOIHandler.lastItemId = nil

-- Refresh state
local refreshFrame = CreateFrame("Frame")
local refreshActive = false
local refreshElapsed, refreshTotal, refreshItemId = 0, 0, nil
local refreshInterval, refreshMaxTime = 0.25, 5.0

---------------------------------------------------------
-- Helper: Copy item tooltip lines
local function APOI_CopyItemTooltipLines(destTooltip, itemId)
    if not itemId or itemId == 0 then
        return 0
    end

    APOI_TempTooltip:ClearLines()
    APOI_TempTooltip:SetOwner(UIParent, "ANCHOR_NONE")
    APOI_TempTooltip:SetHyperlink("item:" .. itemId)

    local copied = 0
    local num = APOI_TempTooltip:NumLines() or 0

    if num == 0 and db.item_level_scaling then
        local lvl = math.min(UnitLevel("player") or (db.max_item_level or 80), db.max_item_level or 80)
        APOI_TempTooltip:ClearLines()
        APOI_TempTooltip:SetHyperlink(string.format("item:%d::::::::%d", itemId, lvl))
        num = APOI_TempTooltip:NumLines() or 0
    end

    for i = 1, num do
        local line = _G["APOI_TempTooltipTextLeft" .. i]
        if line and line:GetText() then
            local r, g, b = line:GetTextColor()
            destTooltip:AddLine(line:GetText(), r, g, b)
            copied = copied + 1
        end
    end
    return copied
end

---------------------------------------------------------
-- Helper: rebuild tooltip in place
function APOIHandler:RebuildCurrentTooltip()
    local pin, mapFile, coord, itemId =
        APOIHandler.lastSelf, APOIHandler.lastMapFile, APOIHandler.lastCoord, APOIHandler.lastItemId
    if not (pin and mapFile and coord) then
        return
    end

    local tooltip = (pin.GetParent and pin:GetParent() == WorldMapButton) and WorldMapTooltip or GameTooltip
    local poiEntry = AscensionPOI_Data[mapFile] and AscensionPOI_Data[mapFile][coord]
    if not poiEntry then
        return
    end

    local poiName = poiEntry.name or poiEntry
    tooltip:ClearLines()
    if db.show_coords then
        local x, y = HandyNotes:getXY(coord)
        tooltip:SetText(poiName .. string.format(" (%.1f, %.1f)", x*100, y*100), 0.6, 0.8, 1.0)
    else
        tooltip:SetText(poiName, 0.6, 0.8, 1.0)
    end

    if itemId and itemId ~= 0 then
        tooltip:AddLine(" ")
        local copied = APOI_CopyItemTooltipLines(tooltip, itemId)
        if copied == 0 then
            tooltip:AddLine("Retrieving item information...", 0.8, 0.8, 0.8)
        end
    end

    tooltip:Show()
end

---------------------------------------------------------
-- OnEnter with refresh logic
function APOIHandler:OnEnter(mapFile, coord)

    local tooltip
    if self.GetParent and self:GetParent() == WorldMapButton then
        tooltip = WorldMapTooltip
        tooltip:SetOwner(self, "ANCHOR_NONE")
        tooltip:ClearAllPoints()
        tooltip:SetPoint("BOTTOMRIGHT", WorldMapFrame, "BOTTOMRIGHT", -10, 10)
    else
        tooltip = GameTooltip
        tooltip:SetOwner(self, (self.GetCenter and self:GetCenter() or 0) > (UIParent:GetCenter() or 0)
            and "ANCHOR_LEFT" or "ANCHOR_RIGHT")
    end

    local poiEntry = AscensionPOI_Data[mapFile] and AscensionPOI_Data[mapFile][coord]
    if not poiEntry then return end

    local poiName = poiEntry.name or poiEntry
    local itemId  = poiEntry.itemId or 0

    APOIHandler.lastSelf = self
    APOIHandler.lastMapFile = mapFile
    APOIHandler.lastCoord = coord
    APOIHandler.lastItemId = itemId

    tooltip:ClearLines()
    if db.show_coords then
        local x, y = HandyNotes:getXY(coord)
        tooltip:SetText(poiName .. string.format(" (%.1f, %.1f)", x*100, y*100), 0.6, 0.8, 1.0)
    else
        tooltip:SetText(poiName, 0.6, 0.8, 1.0)
    end

    if itemId and itemId ~= 0 then
        tooltip:AddLine(" ")
        local itemName = GetItemInfo(itemId)

        if itemName then
            local copied = APOI_CopyItemTooltipLines(tooltip, itemId)
        else
            tooltip:AddLine("Retrieving item information...", 0.8, 0.8, 0.8)

            if not refreshActive then
                refreshActive = true
                refreshElapsed, refreshTotal = 0, 0
                refreshItemId = itemId

                refreshFrame:SetScript("OnUpdate", function(_, elapsed)
                    if not refreshActive then
                        refreshFrame:SetScript("OnUpdate", nil)
                        return
                    end
                    if not (GameTooltip:IsShown() or WorldMapTooltip:IsShown()) then
                        refreshActive = false
                        refreshFrame:SetScript("OnUpdate", nil)
                        return
                    end
                    refreshElapsed = refreshElapsed + elapsed
                    refreshTotal = refreshTotal + elapsed
                    if refreshTotal >= refreshMaxTime then
                        refreshActive = false
                        refreshFrame:SetScript("OnUpdate", nil)
                        return
                    end
                    if refreshElapsed >= refreshInterval then
                        refreshElapsed = 0
                        local name = GetItemInfo(refreshItemId)
                        if name then
                            APOIHandler:RebuildCurrentTooltip()
                            refreshActive = false
                            refreshFrame:SetScript("OnUpdate", nil)
                            return
                        else
                            APOI_TempTooltip:ClearLines()
                            APOI_TempTooltip:SetOwner(UIParent, "ANCHOR_NONE")
                            APOI_TempTooltip:SetHyperlink("item:" .. refreshItemId)
                        end
                    end
                end)
            else
            end
        end
    end

    tooltip:Show()
end

---------------------------------------------------------
-- OnLeave
function APOIHandler:OnLeave(mapFile, coord)
    refreshActive = false
    refreshFrame:SetScript("OnUpdate", nil)

    if self.GetParent and self:GetParent() == WorldMapButton then
        WorldMapTooltip:Hide()
    else
        GameTooltip:Hide()
    end
end

---------------------------------------------------------
-- OnClick (Right-click menu)
local clickMenu = CreateFrame("Frame", "APOIClickMenu", UIParent, "UIDropDownMenuTemplate")

function APOIHandler:OnClick(button, down, mapFile, coord)
    if button == "RightButton" and not down then
        local poiEntry = AscensionPOI_Data[mapFile] and AscensionPOI_Data[mapFile][coord]
        if not poiEntry then return end
        
        local poiName = poiEntry.name or poiEntry
        local isLooted = IsNodeLooted(mapFile, coord)
        
        local menuList = {
            { text = poiName, isTitle = true, notCheckable = true },
            { text = " ", isTitle = true, notCheckable = true },
        }
        
        if isLooted then
            table.insert(menuList, {
                text = "|cffff0000Unmark as looted|r",
                func = function()
                    UnmarkNodeAsLooted(mapFile, coord)
                    print("|cff00ff00HandyNotes Ascension POI:|r " .. poiName .. " unmarked.")
                end,
                notCheckable = true,
            })
        else
            table.insert(menuList, {
                text = "|cff00ff00Mark as looted|r",
                func = function()
                    MarkNodeAsLooted(mapFile, coord)
                    print("|cff00ff00HandyNotes Ascension POI:|r " .. poiName .. " marked as looted.")
                end,
                notCheckable = true,
            })
        end
        
        table.insert(menuList, {
            text = "Cancel",
            func = function() end,
            notCheckable = true,
        })
        
        EasyMenu(menuList, clickMenu, "cursor", 0, 0, "MENU")
    end
end

---------------------------------------------------------
-- Options table
local options = {
    type = "group",
    name = "Ascension POI",
    desc = "Points of Interest for Ascension WoW",
    childGroups = "tab",
    get = function(info) return db[info.arg] end,
    set = function(info, v)
        db[info.arg] = v
        APOI:SendMessage("HandyNotes_NotifyUpdate", "AscensionPOI")

        -- Reapply detection settings when they change
        if info.arg == "enable_auto_detection" or info.arg == "enable_bop_detection" then
            APOI:OnDisable()
            APOI:OnEnable()
        end
    end,
    args = {
        general_tab = {
            type = "group",
            name = "General",
            desc = "General display settings",
            order = 10,
            args = {
                poi_icons = {
                    type = "group",
                    name = "POI Icons",
                    inline = true,
                    order = 10,
                    args = {
                        icon_scale = {
                            type = "range", name = "Icon Scale",
                            min = 0.25, max = 2, step = 0.01,
                            arg = "icon_scale", order = 1,
                        },
                        icon_alpha = {
                            type = "range", name = "Icon Alpha",
                            min = 0, max = 1, step = 0.01,
                            arg = "icon_alpha", order = 2,
                        },
                        show_coords = {
                            type = "toggle", name = "Show Coordinates",
                            arg = "show_coords", order = 3,
                        },
                        show_on_minimap = {
                            type = "toggle", name = "Show on Minimap",
                            arg = "show_on_minimap", order = 4,
                        },
                        item_level_scaling = {
                            type = "toggle", name = "Scale Item Levels",
                            arg = "item_level_scaling", order = 5,
                        },
                        max_item_level = {
                            type = "range", name = "Max Item Level",
                            min = 1, max = 80, step = 1,
                            arg = "max_item_level", order = 6,
                        },
                    },
                },
                poi_filters = {
                    type = "group",
                    name = "POI Filters",
                    inline = true,
                    order = 20,
                    args = {
                        show_unknown_items = {
                            type = "toggle", name = "Show Unknown Items",
                            arg = "show_unknown_items", order = 1,
                        },
                        show_mystic_scrolls = {
                            type = "toggle", name = "Show Mystic Scrolls",
                            arg = "show_mystic_scrolls", order = 2,
                        },
                        show_all_other = {
                            type = "toggle", name = "Show Found Items",
                            arg = "show_all_other", order = 3,
                        },
                    },
                },
                loot_confirmation = {
                    type = "group",
                    name = "Loot Confirmation",
                    inline = true,
                    order = 30,
                    args = {
                        auto_process_on_popup = {
                            type = "toggle",
                            name = "Process when popup opens",
                            desc = "Automatically process detected BOP items as soon as the confirmation popup appears.",
                            arg = "auto_process_on_popup",
                            order = 1,
                        },
                    },
                },
            },
        },
        looted_tab = {
            type = "group",
            name = "Looted Objects",
            desc = "Settings for looted objects tracking",
            order = 20,
            args = {
                detection_header = {
                    type = "header",
                    name = "Auto-Detection Settings",
                    order = 0,
                },
                enable_auto_detection = {
                    type = "toggle",
                    name = "Enable Auto-Detection",
                    desc = "Master switch for all auto-detection features",
                    arg = "enable_auto_detection",
                    order = 1,
                },
                enable_bop_detection = {
                    type = "toggle",
                    name = "BOP Message Detection",
                    desc = "Detect looting through 'bind on pickup' chat messages (RECOMMENDED)",
                    arg = "enable_bop_detection",
                    order = 2,
                    disabled = function() return not db.enable_auto_detection end,
                },
                display_header = {
                    type = "header",
                    name = "Display Settings",
                    order = 10,
                },
                hide_looted = {
                    type = "toggle", 
                    name = "Hide looted objects",
                    desc = "Completely hide objects you've marked as looted",
                    arg = "hide_looted", 
                    order = 11,
                },
                show_looted_dimmed = {
                    type = "toggle", 
                    name = "Show looted objects dimmed",
                    desc = "Show looted objects with reduced transparency (only if 'Hide' is disabled)",
                    arg = "show_looted_dimmed", 
                    order = 12,
                    disabled = function() return db.hide_looted end,
                },
                looted_alpha = {
                    type = "range", 
                    name = "Looted objects transparency",
                    desc = "Transparency level for looted objects",
                    min = 0, max = 1, step = 0.05,
                    arg = "looted_alpha", 
                    order = 13,
                    disabled = function() return db.hide_looted or not db.show_looted_dimmed end,
                },
            },
        },
        stats_tab = {
            type = "group",
            name = "Statistics & Discovery",
            desc = "View statistics and manage discovered objects",
            order = 30,
            args = {
                looted_stats_header = {
                    type = "header",
                    name = "Looted Objects Statistics",
                    order = 0,
                },
                looted_count = {
                    type = "description",
                    name = function() 
                        local count = GetLootedCount()
                        return string.format("|cff00ff00Looted objects:|r %d", count)
                    end,
                    order = 1,
                },
                show_looted_window = {
                    type = "execute",
                    name = "View Looted Objects",
                    desc = "Open a window with the full list of looted objects.",
                    func = function()
                        ShowLootedObjectsWindow()
                    end,
                    order = 2,
                },
                reset_looted = {
                    type = "execute",
                    name = "Reset all looted objects",
                    desc = "Unmark all objects as looted for this character",
                    func = function()
                        StaticPopup_Show("APOI_RESET_LOOTED")
                    end,
                    order = 3,
                },
                discovery_header = {
                    type = "header",
                    name = "Community Discovery System",
                    order = 10,
                },
                info_desc = {
                    type = "description",
                    name = "When you loot BOP objects not in our database, they're automatically recorded as 'discovered objects'. You can export and share these discoveries to help expand the database.",
                    order = 11,
                },
                discovered_count = {
                    type = "description",
                    name = function() 
                        local count = GetDiscoveredCount()
                        return string.format("|cff00ff00Discovered objects:|r %d", count)
                    end,
                    order = 12,
                },
                export_button = {
                    type = "execute",
                    name = "Export Discovered Objects",
                    desc = "Export discovered objects in Data.lua format for sharing",
                    func = function()
                        local exportText = ExportDiscoveredObjects()
                        ShowExportWindow(exportText)
                    end,
                    order = 14,
                },
                clear_discovered = {
                    type = "execute",
                    name = "Clear discovered objects",
                    desc = "Remove all discovered objects from your database",
                    func = function()
                        StaticPopup_Show("APOI_CLEAR_DISCOVERED")
                    end,
                    order = 15,
                },
                corrections_header = {
                    type = "header",
                    name = "Database Corrections",
                    order = 20,
                },
                corrections_info = {
                    type = "description",
                    name = "Location matches with different names are stored here so you can fix existing database entries.",
                    order = 21,
                },
                corrections_count = {
                    type = "description",
                    name = function()
                        local count = GetCorrectionCount()
                        return string.format("|cffff8800Correction candidates:|r %d", count)
                    end,
                    order = 22,
                },
                export_corrections = {
                    type = "execute",
                    name = "Export Correction Candidates",
                    desc = "Export potential database corrections for review",
                    func = function()
                        local exportText = ExportCorrectionCandidates()
                        ShowExportWindow(exportText, "HandyNotes Ascension POI - Export Corrections", nil, "Share this list so the database can be updated.")
                    end,
                    order = 23,
                },
                clear_corrections = {
                    type = "execute",
                    name = "Clear correction candidates",
                    desc = "Remove all stored correction candidates",
                    func = function()
                        StaticPopup_Show("APOI_CLEAR_CORRECTIONS")
                    end,
                    order = 24,
                },
            },
        },
    },
}

---------------------------------------------------------
-- Popup for reset confirmation
StaticPopupDialogs["APOI_RESET_LOOTED"] = {
    text = "Are you sure you want to unmark all looted objects?",
    button1 = "Yes",
    button2 = "No",
    OnAccept = function()
        ResetAllLooted()
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

-- Popup for clear discovered objects
StaticPopupDialogs["APOI_CLEAR_DISCOVERED"] = {
    text = "Are you sure you want to clear all discovered objects?",
    button1 = "Yes",
    button2 = "No",
    OnAccept = function()
        if db.discoveredNodes then
            db.discoveredNodes = {}
            print("|cff00ff00HandyNotes Ascension POI:|r Discovered objects database cleared.")
        end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

StaticPopupDialogs["APOI_CLEAR_CORRECTIONS"] = {
    text = "Are you sure you want to clear all correction candidates?",
    button1 = "Yes",
    button2 = "No",
    OnAccept = function()
        if db.correctionNodes then
            db.correctionNodes = {}
            print("|cff00ff00HandyNotes Ascension POI:|r Correction candidates cleared.")
        end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

---------------------------------------------------------
-- Addon initialization
function APOI:OnInitialize()
    self.db = LibStub("AceDB-3.0"):New("HandyNotesAscensionPOIDB", defaults, true)
    db = self.db.profile
    
    -- Migrate old data structure if needed
    if not db.lootedNodes then
        db.lootedNodes = {}
    end
    
    -- Make lootedNodes available at char level for per-character tracking
    if not self.db.char.lootedNodes then
        self.db.char.lootedNodes = {}
    end
    
    -- Use character-specific looted nodes
    db.lootedNodes = self.db.char.lootedNodes

    if not self.db.char.discoveredNodes then
        self.db.char.discoveredNodes = {}
    end
    if not self.db.char.correctionNodes then
        self.db.char.correctionNodes = {}
    end

    db.discoveredNodes = self.db.char.discoveredNodes
    db.correctionNodes = self.db.char.correctionNodes
    
    -- Register plugin with HandyNotes for map functionality
    HandyNotes:RegisterPluginDB("AscensionPOI", APOIHandler, nil)
    
    -- Register standalone options panel at addon level (same level as HandyNotes)
    local AceConfig = LibStub("AceConfig-3.0", true)
    local AceConfigDialog = LibStub("AceConfigDialog-3.0", true)
    
    if AceConfig and AceConfigDialog then
        -- Register main options table
        AceConfig:RegisterOptionsTable("HandyNotes_Ascension_POI", options)
        AceConfigDialog:AddToBlizOptions("HandyNotes_Ascension_POI", "HandyNotes: Ascension POI")
        
        -- Add slash command to open options
        SLASH_HNAPOI1 = "/hnapoi"
        SLASH_HNAPOI2 = "/ascensionpoi"
        SlashCmdList["HNAPOI"] = function()
            InterfaceOptionsFrame_OpenToCategory("HandyNotes: Ascension POI")
            InterfaceOptionsFrame_OpenToCategory("HandyNotes: Ascension POI") -- Call twice for proper focus
        end
        
    print("|cff00ff00HandyNotes Ascension POI:|r Opciones disponibles con /hnapoi o /ascensionpoi")
    else
    print("|cffff0000HandyNotes Ascension POI:|r Ace3 no encontrado; usa el panel de HandyNotes.")
        -- Fallback: register with HandyNotes as before
        HandyNotes:RegisterPluginDB("AscensionPOI", APOIHandler, options)
    end
    
    print("|cff00ff00HandyNotes Ascension POI:|r Usa /hnapoi para abrir la configuración.")
end

function APOI:OnEnable() 
    -- Register events for auto-detection
    if db.enable_auto_detection then
        if db.enable_bop_detection then
            -- Initialize BOP popup monitoring instead of chat filters
            -- Try to hook StaticPopup_Show first
            HookBOPConfirmation()
            
            -- Also start monitoring popup frames as backup
            MonitorBOPPopups()
        end
    end
end

function APOI:OnDisable() 
    self:UnregisterAllEvents()
    
    -- Remove chat filters (kept for compatibility)
    ChatFrame_RemoveMessageEventFilter("CHAT_MSG_SYSTEM", ChatFilter)
    ChatFrame_RemoveMessageEventFilter("CHAT_MSG_LOOT", ChatFilter)
end

---------------------------------------------------------
-- Slash Commands for Testing

SLASH_APOITEST1 = "/apoitest"
SlashCmdList["APOITEST"] = function(msg)
    if msg == "bop" or msg == "test" then
        -- Test BOP popup simulation
        print("|cffff8800APOI Test:|r Simulating BOP popup for 'Forgotten Shipment'")
        StaticPopup_Show("LOOT_BIND", "Forgotten Shipment")
    elseif msg == "popup" then
        -- Test direct popup monitoring
        local testItemName = "Takar's Old Wand"
        print("|cffff8800APOI Test:|r Testing direct BOP processing for: " .. testItemName)
        
        local mapFile, coord, poiEntry = FindObjectByName(testItemName)
        if mapFile and coord and not IsNodeLooted(mapFile, coord) then
            MarkNodeAsLooted(mapFile, coord)
            print("|cff00ff00APOI Test:|r Would mark as looted: " .. poiEntry.name .. " in " .. mapFile)
        else
            if not mapFile then
                print("|cffff0000APOI Test:|r Item '" .. testItemName .. "' not found in database")
            else
                print("|cffff8800APOI Test:|r Item already looted")
            end
        end
    elseif msg:match("^test (.+)") then
        -- Test with custom item name
        local itemName = msg:match("^test (.+)")
        print("|cffff8800APOI Test:|r Testing BOP processing for: " .. itemName)
        
        local mapFile, coord, poiEntry = FindObjectByName(itemName)
        if mapFile and coord then
            print("|cff00ff00APOI Test:|r Found '" .. poiEntry.name .. "' in " .. mapFile .. " at coord " .. coord)
        else
            print("|cffff0000APOI Test:|r '" .. itemName .. "' not found in database")
        end
    elseif msg == "totem" then
        -- Test search for Southfury Totem specifically
        local mapFile, coord, poiEntry = FindObjectByName("Southfury Totem")
        if mapFile then
            print("|cff00ff00APOI Search:|r Found '" .. poiEntry.name .. "' in " .. mapFile .. " at coord " .. coord)
        else
            print("|cffff0000APOI Search:|r 'Southfury Totem' not found in database")
        end
    elseif msg == "testtotem" then
        -- Test BOP processing for Southfury Totem
        local testText = "Looting Southfury Totem will bind it to you."
        print("|cffff8800APOI Test:|r Testing extraction from: " .. testText)
        
        local itemName = testText:match("%[(.-)%]")
        if not itemName then
            -- Try to match "Looting XXXX will bind" where XXXX can be multiple words
            itemName = testText:match("Looting (.+) will bind")
            if itemName then
                -- Clean up any trailing "it to you" or similar
                itemName = itemName:gsub(" it$", ""):gsub(" to$", ""):gsub(" you$", "")
            end
        end
        
        print("|cffff8800APOI Test:|r Extracted name: " .. (itemName or "nil"))
        
        if itemName then
            local mapFile, coord, poiEntry = FindObjectByName(itemName)
            if mapFile then
                print("|cff00ff00APOI Test:|r Found in database: " .. poiEntry.name .. " in " .. mapFile)
                if not IsNodeLooted(mapFile, coord) then
                    print("|cff00ff00APOI Test:|r Object is not looted yet")
                else
                    print("|cffff8800APOI Test:|r Object is already marked as looted")
                end
            else
                print("|cffff0000APOI Test:|r Not found in database: " .. itemName)
            end
        end
    elseif msg:match("^add (.+)") then
        -- Add current location as new object: /apoitest add ItemName
        local itemName = msg:match("^add (.+)")
        local mapFile = GetCurrentMapZone()
        if mapFile then
            local x, y = GetPlayerMapPosition("player")
            if x and y and x > 0 and y > 0 then
                local coord = HandyNotes:getCoord(x, y)
                -- Initialize map if it doesn't exist
                if not AscensionPOI_Data[mapFile] then
                    AscensionPOI_Data[mapFile] = {}
                end
                -- Add the object
                AscensionPOI_Data[mapFile][coord] = { itemId = 0, name = itemName }
                print("|cff00ff00APOI:|r Added '" .. itemName .. "' at your current location in " .. mapFile)
                -- Refresh the map
                APOI:SendMessage("HandyNotes_NotifyUpdate", "AscensionPOI")
            else
                print("|cffff0000APOI:|r Could not get your current position")
            end
        else
            print("|cffff0000APOI:|r Could not get current map zone")
        end
    elseif msg == "status" then
        -- Show current settings
        print("|cff00ff00APOI Status:|r")
        print("Auto-detection: " .. (db.enable_auto_detection and "ON" or "OFF"))
        print("BOP detection: " .. (db.enable_bop_detection and "ON" or "OFF"))
        print("Looted objects: " .. GetLootedCount())
        print("Discovered objects: " .. GetDiscoveredCount())
    elseif msg == "export" then
        -- Export discovered objects
        local exportText = ExportDiscoveredObjects()
        ShowExportWindow(exportText)
    elseif msg == "discovered" then
        -- Show discovered objects
        local count = GetDiscoveredCount()
        if count > 0 then
            print("|cff00ff00APOI Discovered Objects:|r " .. count .. " total")
            if db.discoveredNodes then
                for mapFile, nodes in pairs(db.discoveredNodes) do
                    for coord, objData in pairs(nodes) do
                        local x, y = HandyNotes:getXY(coord)
                        print(string.format("- %s in %s (%.1f, %.1f) - by %s", 
                            objData.name, mapFile, x*100, y*100, objData.discoveredBy or "Unknown"))
                    end
                end
            end
        else
            print("|cffffcc00APOI:|r No discovered objects yet")
        end
    elseif msg == "cleardiscovered" then
        -- Clear discovered objects database
        if db.discoveredNodes then
            db.discoveredNodes = {}
            print("|cff00ff00APOI:|r Discovered objects database cleared")
        end
    elseif msg == "testdiscovery" then
        -- Create test discovered objects for testing the feature
        local testObjects = {
            {name = "Mysterious Ancient Relic", zone = "Elwynn", x = 0.45, y = 0.67},
            {name = "Forgotten Tome of Secrets", zone = "Westfall", x = 0.33, y = 0.71},
            {name = "Enchanted Crystal Fragment", zone = "Redridge", x = 0.52, y = 0.42},
            {name = "Lost Adventurer's Pack", zone = "Duskwood", x = 0.28, y = 0.56},
            {name = "Ancient Druidic Stone", zone = "Ashenvale", x = 0.61, y = 0.38}
        }
        
        local count = 0
        for _, obj in ipairs(testObjects) do
            if AddDiscoveredObject(obj.name, obj.zone, obj.x, obj.y) then
                count = count + 1
            end
        end
        
        print("|cff00ff00APOI Test:|r Created " .. count .. " test discovered objects")
        print("|cffffcc00TIP:|r Use '/apoitest export' to see the export format or check the options panel")
    elseif msg == "simulatebop" then
        -- Simulate finding a BOP object not in database
        local testName = "Test Unknown Object " .. math.random(1000, 9999)
        local currentMap = GetCurrentMapZone()
        if currentMap then
            local x, y = GetPlayerMapPosition("player")
            if x and y and x > 0 and y > 0 then
                if AddDiscoveredObject(testName, currentMap, x, y) then
                    print("|cff00ff00APOI Test:|r Simulated discovery of '" .. testName .. "' at your current location")
                end
            else
                print("|cffff0000APOI Test:|r Could not get your position")
            end
        else
            print("|cffff0000APOI Test:|r Could not get current map")
        end
    else
        print("|cff00ff00APOI Test Commands:|r")
        print("/apoitest bop - Test BOP popup simulation")
        print("/apoitest popup - Test direct BOP processing")
        print("/apoitest test <ItemName> - Test with custom item name")
        print("/apoitest totem - Search for 'Southfury Totem' in database")
    print("/apoitest testtotem - Test extraction of 'Southfury Totem' from popup text")
    print("/apoitest add <ItemName> - Add current location as new object")
    print("/apoitest status - Show current status")
        print("|cff00ff00APOI Discovered Objects:|r")
        print("/apoitest discovered - List all discovered objects")
        print("/apoitest export - Export discovered objects as text")
        print("/apoitest cleardiscovered - Clear discovered objects database")
        print("/apoitest testdiscovery - Create test discovered objects for testing")
        print("/apoitest simulatebop - Simulate discovering a BOP object at your location")
    end
end
