local currentUnit
local shownText
local enlargedLine
local originalFont
local elapsedSinceRefresh = 0

local function IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

local function ClassColor(unit, allowSecret)
    local isPlayer = UnitIsPlayer(unit)
    local hidden = IsSecret(isPlayer)
    if not hidden and not isPlayer then
        return nil
    end
    local _, class = UnitClass(unit)
    hidden = hidden or IsSecret(class)
    if not hidden then
        return class and RAID_CLASS_COLORS[class]
    end
    if allowSecret and C_ClassColor and class then
        return C_ClassColor.GetClassColor(class)
    end
    return nil
end

local function RemovePlain(text, part)
    if part == "" then
        return text
    end
    local s, e = text:find(part, 1, true)
    if not s then
        return text
    end
    return text:sub(1, s - 1) .. text:sub(e + 1)
end

local function WithoutTitle(fullName, unit)
    local name, titled = UnitName(unit), UnitPVPName(unit)
    if IsSecret(fullName) or IsSecret(name) or IsSecret(titled) or not name or not titled then
        return fullName
    end
    local s, e = titled:find(name, 1, true)
    if not s then
        return fullName
    end
    fullName = RemovePlain(fullName, titled:sub(1, s - 1))
    return RemovePlain(fullName, titled:sub(e + 1))
end

local function FullName(unit)
    if C_TooltipInfo then
        local data = C_TooltipInfo.GetUnit(unit)
        local firstLine = data and data.lines and data.lines[1]
        if firstLine and firstLine.leftText and (IsSecret(firstLine.leftText) or firstLine.leftText ~= "") then
            return WithoutTitle(firstLine.leftText, unit)
        end
    end
    return UnitName(unit)
end

local function GroupUnits()
    local units = { "player" }
    for i = 1, 40 do
        local unit = "raid" .. i
        local isMe = UnitIsUnit(unit, "player")
        if UnitExists(unit) and (IsSecret(isMe) or not isMe) then
            table.insert(units, unit)
        end
    end
    if #units == 1 then
        for i = 1, 4 do
            if UnitExists("party" .. i) then
                table.insert(units, "party" .. i)
            end
        end
    end
    return units
end

local function GroupMemberToken(unit)
    for _, member in ipairs(GroupUnits()) do
        local same = UnitIsUnit(unit, member)
        if not IsSecret(same) and same then
            return member
        end
    end
    return unit
end

local function TargetText(unit)
    local target = unit .. "target"
    if not UnitExists(target) then
        return nil
    end
    target = GroupMemberToken(target)
    local color = ClassColor(target, true)
    local name = color and FullName(target) or UnitName(target)
    if color then
        return color:WrapTextInColorCode(name)
    end
    local r, g, b = UnitSelectionColor(target)
    if type(r) ~= "number" then
        return name
    end
    return CreateColor(r, g, b):WrapTextInColorCode(name)
end

local function ColorName(tooltip, unit)
    local color = ClassColor(unit)
    local nameLine = _G[tooltip:GetName() .. "TextLeft1"]
    if color and nameLine then
        nameLine:SetTextColor(color.r, color.g, color.b)
    end
end

local function AddGuildRank(tooltip, unit)
    local guildName, rankName = GetGuildInfo(unit)
    if not guildName or not rankName then
        return
    end
    for i = 2, tooltip:NumLines() do
        local line = _G[tooltip:GetName() .. "TextLeft" .. i]
        local text = line and line:GetText()
        if text and text:find(guildName, 1, true) then
            line:SetText(text .. " |cff00ff00[" .. rankName .. "]|r")
            tooltip:Show()
            return
        end
    end
end

local function TargetOf(member)
    if member == "player" then
        return "target"
    end
    return member .. "target"
end

local function MemberName(member)
    local name = UnitName(member)
    local color = ClassColor(member, true)
    return color and color:WrapTextInColorCode(name) or name
end

local function TargetedByText(unit)
    if IsInInstance() then
        return nil
    end
    local names = {}
    for _, member in ipairs(GroupUnits()) do
        local same = UnitIsUnit(TargetOf(member), unit)
        if IsSecret(same) then
            return nil
        end
        if same then
            table.insert(names, MemberName(member))
        end
    end
    if #names == 0 then
        return nil
    end
    return table.concat(names, ", ")
end

local function State(targetText, targetedBy)
    if not targetText and not targetedBy then
        return nil
    end
    return (targetText or "") .. "|" .. (targetedBy or "")
end

local function TooltipUnit(tooltip)
    local _, unit = tooltip:GetUnit()
    if unit and not IsSecret(unit) then
        return unit
    end
    local owner = tooltip:GetOwner()
    if not owner or owner == WorldFrame or owner == UIParent then
        return "mouseover"
    end
    local frameUnit = owner.unit or (owner.GetAttribute and owner:GetAttribute("unit"))
    if frameUnit and not IsSecret(frameUnit) then
        return frameUnit
    end
    return nil
end

local function OnUnitTooltip(tooltip)
    if tooltip ~= GameTooltip then
        return
    end
    local unit = TooltipUnit(tooltip)
    if not unit or not UnitExists(unit) then
        return
    end
    currentUnit = unit
    ColorName(tooltip, unit)
    AddGuildRank(tooltip, unit)

    local targetText = TargetText(unit)
    local targetedBy = TargetedByText(unit)
    shownText = State(targetText, targetedBy)
    if targetText then
        tooltip:AddLine("Target: " .. targetText)
        enlargedLine = _G[tooltip:GetName() .. "TextLeft" .. tooltip:NumLines()]
        originalFont = { enlargedLine:GetFont() }
        enlargedLine:SetFont(originalFont[1], originalFont[2] + 2, originalFont[3])
    end
    if targetedBy then
        local label = NORMAL_FONT_COLOR
        tooltip:AddLine("Targeted by: " .. targetedBy, label.r, label.g, label.b, true)
    end
    tooltip:Show()
end

local function RefreshTarget(tooltip, elapsed)
    elapsedSinceRefresh = elapsedSinceRefresh + elapsed
    if elapsedSinceRefresh < 0.2 or not currentUnit then
        return
    end
    elapsedSinceRefresh = 0
    if not UnitExists(currentUnit) then
        return
    end
    local state = State(TargetText(currentUnit), TargetedByText(currentUnit))
    if IsSecret(state) or IsSecret(shownText) then
        return
    end
    if state ~= shownText then
        tooltip:SetUnit(currentUnit)
    end
end

local function ClearUnit()
    if enlargedLine then
        enlargedLine:SetFont(originalFont[1], originalFont[2], originalFont[3])
        enlargedLine = nil
    end
    currentUnit = nil
    shownText = nil
end

local reportedErrors = {}

local function Safe(handler)
    return function(...)
        local ok, err = pcall(handler, ...)
        if not ok and not reportedErrors[err] then
            reportedErrors[err] = true
            print("|cffff5555InfoToolTips error:|r " .. tostring(err))
        end
    end
end

if TooltipDataProcessor and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, Safe(OnUnitTooltip))
else
    GameTooltip:HookScript("OnTooltipSetUnit", Safe(OnUnitTooltip))
end
GameTooltip:HookScript("OnUpdate", Safe(RefreshTarget))
GameTooltip:HookScript("OnTooltipCleared", ClearUnit)
GameTooltip:HookScript("OnHide", ClearUnit)
