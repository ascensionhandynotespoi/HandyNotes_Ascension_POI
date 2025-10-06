---------------------------------------------------------
-- Addon declaration
HandyNotes_AscensionPOI = LibStub("AceAddon-3.0"):NewAddon("HandyNotes_AscensionPOI", "AceEvent-3.0")
local APOI = HandyNotes_AscensionPOI

---------------------------------------------------------
-- Our db upvalue and db defaults
local db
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

            if poiEntry then
                local poiName = poiEntry.name or poiEntry
                local itemId  = poiEntry.itemId or 0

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

                if shouldShow then
                    return state, nil, iconTexture, db.icon_scale, db.icon_alpha
                end
            end

            state, value = next(t, state)
        end
    end

    function APOIHandler:GetNodes(mapFile, minimap)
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
-- Options table
local options = {
    type = "group",
    name = "Ascension POI",
    desc = "Points of Interest for Ascension WoW",
    get = function(info) return db[info.arg] end,
    set = function(info, v)
        db[info.arg] = v
        APOI:SendMessage("HandyNotes_NotifyUpdate", "AscensionPOI")
    end,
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
    },
}

---------------------------------------------------------
-- Addon initialization
function APOI:OnInitialize()
    self.db = LibStub("AceDB-3.0"):New("HandyNotesAscensionPOIDB", defaults)
    db = self.db.profile
    HandyNotes:RegisterPluginDB("AscensionPOI", APOIHandler, options)
end

function APOI:OnEnable() end
function APOI:OnDisable() end
