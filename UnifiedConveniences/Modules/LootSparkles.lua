local _, addon = ...

local target = "softinteract"
local interactMode = "SoftTargetInteract"
local iconSize = "SoftTargetNameplateSize"
local objectIcon = "SoftTargetIconGameObject"
local interactionPlate = "SoftTargetNameplateInteract"
local onlyInRange = "SoftTargetInteractOnlyInRange"
local interactRange = "SoftTargetInteractRange"
local objectCVars = { iconSize, objectIcon, interactionPlate }
local managedCVars = { interactMode, onlyInRange, iconSize, objectIcon, interactionPlate }
local glintStyle = {
    texture = "Interface\\Cooldown\\star4",
    coreSizeRatio = 0.65,
    size = 24,
    anchorOffsetY = -10,
    dimAlpha = 0.35,
    pulseAlpha = 0.12,
    pulseSeconds = 0.55,
    refreshSeconds = 0.2,
    plateWaitSeconds = 0.75,
    particles = {
        { x = -7, y = -2, driftX = -3, driftY = 4, size = 8, delay = 0 },
        { x = -2, y = 4, driftX = 2, driftY = 3, size = 10, delay = 0.13 },
        { x = 5, y = 0, driftX = 3, driftY = 5, size = 7, delay = 0.27 },
        { x = 8, y = -5, driftX = -2, driftY = 4, size = 6, delay = 0.39 },
    },
}
local starSymbol = addon.friendlyIndicatorCategories[2]

addon.lootSparkleCategories = {
    { "quests", "Quest Objects",
        "Show sparkles on active quest objects. Some objects need a mouseover first.",
        default = true },
    { "books", "Books and Readables" },
    { "containers", "Chests and Containers" },
    { "other", "Other Interactables" },
}
addon.lootSparkleGathering = {
    { "auto", "Auto", "Show gathering sparkles when the object is in reach and the game allows you to gather it.", default = true },
    { "herbs", "Herbs" },
    { "ores", "Ores" },
}

-- Object IDs supplement the cursor when the game uses a generic interaction icon.
local objectIDs = {
    herbs = { 1617, 1618, 1620 },
    ores = { 1731, 1732, 175404 },
    books = { 175735, 175738, 175740, 175762, 179741 },
    containers = { 2849, 2850, 2852, 2855, 2857, 4149, 74448, 75293, 106318, 106319, 153451, 153453, 153454 },
}
local objectCategories = {}
for category, ids in pairs(objectIDs) do
    for _, id in ipairs(ids) do
        objectCategories[id] = category
    end
end

local cursorActions = {
    GatherHerbs = "herbs",
    Mine = "ores",
    Quest = "quests",
    QuestRepeatable = "quests",
    QuestTurnIn = "quests",
    QuestInteract = "quests",
    Loot = "other",
    LootAll = "other",
    PickLock = "containers",
    Pickup = "other",
    Interact = "other",
}
local cursorCategories = {}
for name, category in pairs(cursorActions) do
    cursorCategories[name:lower()] = category
end

local function IsReadable(value, expectedType)
    return not issecretvalue(value) and type(value) == expectedType
end

local function IsTrue(value)
    return IsReadable(value, "boolean") and value
end

local function GetGUID(unit)
    local guid = UnitGUID(unit)
    if IsReadable(guid, "string") then
        return guid
    end
end

local function GetObjectID(guid)
    return guid and tonumber(guid:match("^GameObject%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
end

local function IsActiveQuest(id)
    if not IsReadable(id, "number") or id <= 0 or not IsTrue(C_QuestLog.IsOnQuest(id)) then
        return false
    end
    local complete = C_QuestLog.IsComplete(id)
    return IsReadable(complete, "boolean") and not complete
end

local function GetTooltipQuests(data)
    if not IsReadable(data, "table") or not IsReadable(data.type, "number")
        or data.type ~= Enum.TooltipDataType.Object or not IsReadable(data.lines, "table") then
        return
    end
    local quests
    for _, line in ipairs(data.lines) do
        if IsReadable(line, "table") and IsReadable(line.type, "number")
            and line.type == Enum.TooltipDataLineType.QuestTitle and IsActiveQuest(line.id) then
            quests = quests or {}
            quests[line.id] = true
        end
    end
    return quests
end

local function HasLearnedQuest(quests)
    if quests then
        for id in pairs(quests) do
            if IsActiveQuest(id) then
                return true
            end
            quests[id] = nil
        end
    end
    return false
end

local function GetObjectName(unit)
    local ok, name = pcall(UnitName, unit)
    if ok and IsReadable(name, "string") and name ~= "" then
        return name
    end
end

local function HasNativeQuest(unit)
    local ok, related = pcall(C_QuestLog.UnitIsRelatedToActiveQuest, unit)
    if ok and IsTrue(related) then
        return true
    end
    local readable, data = pcall(C_TooltipInfo.GetUnit, unit)
    return readable and GetTooltipQuests(data) ~= nil
end

local function ReadCVar(name)
    local value, _, _, perCharacter, locked, secure, readOnly = C_CVar.GetCVarInfo(name)
    if IsReadable(value, "string") then
        return value, perCharacter and GetGUID("player") or (not perCharacter and "account"),
            locked == false and secure == false and readOnly == false
    end
end

local function CanUseInteract(value)
    local mode = tonumber(value)
    local flags = Enum.SoftTargetEnableFlags
    if mode == flags.Any then
        return true
    end
    if mode == flags.Gamepad or mode == flags.Kbm then
        if IsTrue(UnitIsGameObject(target)) or IsTrue(UnitExists(target)) then
            return true
        end
        local gamepadEnabled = C_GamePad and C_GamePad.IsEnabled()
        return (mode == flags.Gamepad and gamepadEnabled == true)
            or (mode == flags.Kbm and gamepadEnabled == false)
    end
    return false
end

local function CreateCursorReader(parent)
    local probe = parent:CreateTexture()
    probe:Hide()
    local knownFiles = {}
    for name in pairs(cursorActions) do
        for _, prefix in ipairs({ "", "Unable" }) do
            probe:SetTexture("Interface\\Cursor\\" .. prefix .. name)
            local id = probe:GetTextureFileID()
            if IsReadable(id, "number") and id > 0 then
                knownFiles[id] = (prefix .. name):lower()
            end
        end
    end

    local function CursorName(value)
        if IsReadable(value, "string") then
            local name = value:lower():match("[^\\/]+$")
            return name and name:gsub("%.blp$", ""):gsub("^cursor[%s_]+", ""):gsub("^crosshair_", ""):gsub("_%d+$", "")
        end
    end

    local function Classify(name)
        if name then
            local action = name:gsub("^unable", "")
            return cursorCategories[action], action ~= name
        end
    end

    return function(unit)
        if not SetUnitCursorTexture then
            return
        end
        probe:SetTexture(nil)
        local success, hasCursor = pcall(SetUnitCursorTexture, probe, unit, nil, true)
        if not success or not IsTrue(hasCursor) then
            return
        end
        local category, blocked = Classify(CursorName(probe:GetAtlas()))
        if category or blocked then
            return category, blocked
        end
        category, blocked = Classify(CursorName(probe:GetTextureFilePath()))
        if category or blocked then
            return category, blocked
        end
        local id = probe:GetTextureFileID()
        if IsReadable(id, "number") then
            return Classify(knownFiles[id])
        end
    end
end

local function IsGathering(category)
    return category == "herbs" or category == "ores"
end

local function IsVisiblePlate(plate)
    if issecretvalue(plate) or not plate or plate:IsForbidden() or not IsTrue(plate:IsVisible()) then
        return false
    end
    local unitFrame = plate.UnitFrame
    return not issecretvalue(unitFrame) and (not unitFrame or not unitFrame:IsForbidden())
end

local function AddGlintPulse(group, style, region)
    local alpha = group:CreateAnimation("Alpha")
    if region then
        alpha:SetTarget(region)
    end
    alpha:SetFromAlpha(glintStyle.pulseAlpha)
    alpha:SetToAlpha(1)
    alpha:SetStartDelay(style.delay)
    alpha:SetDuration(glintStyle.pulseSeconds)
    alpha:SetSmoothing("IN_OUT")

    local drift = group:CreateAnimation("Translation")
    if region then
        drift:SetTarget(region)
    end
    drift:SetOffset(style.driftX, style.driftY)
    drift:SetStartDelay(style.delay)
    drift:SetDuration(glintStyle.pulseSeconds)
    drift:SetSmoothing("IN_OUT")
end

local function CreateGlint()
    local glint = CreateFrame("Frame", nil, UIParent)
    glint:Hide()
    glint:SetSize(glintStyle.size, glintStyle.size)
    glint:SetIgnoreParentAlpha(true)
    local particles, pulses = {}, {}
    for index, style in ipairs(glintStyle.particles) do
        local sparkle = glint:CreateTexture(nil, "OVERLAY")
        sparkle:SetSize(style.size, style.size)
        sparkle:SetPoint("CENTER", glint, "CENTER", style.x, style.y)
        sparkle:SetTexture(glintStyle.texture)
        sparkle:SetBlendMode("ADD")

        -- A transparent centre preserves the selected tint over bright scenery.
        local core = glint:CreateTexture(nil, "OVERLAY", nil, 1)
        local coreSize = style.size * glintStyle.coreSizeRatio
        core:SetSize(coreSize, coreSize)
        core:SetPoint("CENTER", glint, "CENTER", style.x, style.y)
        addon.SetFriendlyIndicatorTexture(core, starSymbol)
        core:SetBlendMode("BLEND")
        core:Hide()

        local pulse = sparkle:CreateAnimationGroup()
        pulse:SetLooping("BOUNCE")
        AddGlintPulse(pulse, style)
        AddGlintPulse(pulse, style, core)
        particles[index], pulses[index] = { glow = sparkle, core = core }, pulse
    end
    glint:SetScript("OnShow", function()
        for _, pulse in ipairs(pulses) do
            pulse:Play()
        end
    end)
    glint:SetScript("OnHide", function()
        for _, pulse in ipairs(pulses) do
            pulse:Stop()
        end
    end)
    return glint, particles
end

local function IsColourChannel(value)
    return type(value) == "number" and value >= 0 and value <= 1
end

function addon.GetLootSparkleColour(settings, category)
    local colour = settings.colours[category]
    if type(colour) == "table" and IsColourChannel(colour.r)
        and IsColourChannel(colour.g) and IsColourChannel(colour.b) then
        return colour
    end
    return NORMAL_FONT_COLOR
end

function addon.ApplyLootSparkleFilterDefaults(settings, reset)
    if reset or type(settings.colours) ~= "table" then
        settings.colours = {}
    end
    for _, group in ipairs({ addon.lootSparkleCategories, addon.lootSparkleGathering }) do
        for _, option in ipairs(group) do
            local key = option[1]
            if reset or type(settings[key]) ~= "boolean" then
                settings[key] = option.default == true
            end
        end
    end
end

local function HasFilters(settings)
    return settings.quests or settings.books or settings.containers or settings.other or settings.herbs or settings.ores
end

function addon.InitializeLootSparkles(settings)
    local events = CreateFrame("Frame")
    if type(settings.pendingCVars) ~= "table" then
        settings.pendingCVars = {}
    end
    local pending = settings.pendingCVars
    local outdoors, inCombat, writing, yielded, interactWriteFailed
    local previouslyEnabled = settings.enabled
    local hasFilters = HasFilters(settings)
    local settingsPanel, activeValues
    local glint, particles, appliedColour, readCursor, ticker, attachedPlate, attachedUnit
    local plateUnit, interactionGUID
    local selectedGUID, objectPrepared, plateDeadline, skipSelection
    local questObjects, questNames = {}, {}
    local checkedQuestGUID, isQuestObject, questRefreshQueued

    local function GetInteractionGUID()
        local guid = UnitGUID(target)
        if issecretvalue(guid) then
            return
        end
        if IsReadable(guid, "string") and guid ~= "" then
            return GetObjectID(guid) and guid or nil
        end
        -- For objects the soft-target event can have a GUID before the unit token does.
        return interactionGUID
    end

    local function SetValue(name, value)
        writing = true
        pcall(C_CVar.SetCVar, name, value)
        writing = false
        local actual = ReadCVar(name)
        if activeValues then
            activeValues[name] = actual
        end
        return actual
    end

    local function UseValue(name, desired)
        local original, scope, writable = ReadCVar(name)
        if original == desired then
            return true
        end
        if not writable or not scope then
            return false
        end
        if type(pending[name]) ~= "table" then
            pending[name] = {}
        end
        local records = pending[name]
        if records[scope] then
            return false
        end
        records[scope] = { original = original, applied = desired }
        local actual = SetValue(name, desired)
        if actual and actual ~= desired then
            records[scope] = nil
        end
        return actual == desired
    end

    local function Restore(names)
        if not outdoors or inCombat or InCombatLockdown() then
            return false
        end
        local complete = true
        for index = #names, 1, -1 do
            local name = names[index]
            local records = pending[name]
            if type(records) == "table" and next(records) then
                local current, scope, writable = ReadCVar(name)
                local record = scope and records[scope]
                if not scope then
                    complete = false
                elseif type(record) == "table" then
                    if current ~= record.applied then
                        records[scope] = nil
                    elseif writable and IsReadable(record.original, "string")
                        and SetValue(name, record.original) == record.original then
                        records[scope] = nil
                    else
                        complete = false
                    end
                end
            end
        end
        return complete
    end

    local function HideGlint()
        if glint then
            glint:Hide()
        end
    end

    local function ClearTarget()
        HideGlint()
        if ticker then
            ticker:Cancel()
            ticker = nil
        end
        objectPrepared, plateDeadline, attachedPlate, attachedUnit = nil, nil, nil, nil
    end

    local function SkipSelection(recheckOnPlateAdded)
        skipSelection = recheckOnPlateAdded and "latePlate" or true
        ClearTarget()
        Restore(objectCVars)
    end

    local function Stop()
        activeValues = nil
        interactionGUID = nil
        selectedGUID, skipSelection, plateUnit = nil, nil, nil
        checkedQuestGUID = nil
        ClearTarget()
        Restore(managedCVars)
    end

    local function CanDisplay()
        return hasFilters and outdoors and not inCombat and not InCombatLockdown()
            and not (settingsPanel and settingsPanel:IsShown()) and settings.enabled and not yielded
    end

    local function FindPlate(guid, checkExistingPlates)
        local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, target)
        if ok and IsVisiblePlate(plate) then
            local unit = plate.GetUnit and plate:GetUnit()
            if not issecretvalue(unit) and (not unit or unit == target
                or (IsReadable(unit, "string") and GetGUID(unit) == guid)) then
                return plate
            end
        end
        if plateUnit and GetGUID(plateUnit) == guid then
            ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, plateUnit)
            if ok and IsVisiblePlate(plate) then
                return plate
            end
        end
        if checkExistingPlates then
            local unit = UnitTokenFromGUID and UnitTokenFromGUID(guid)
            if IsReadable(unit, "string") and unit ~= target and GetGUID(unit) == guid then
                ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
                if ok and IsVisiblePlate(plate) then
                    plateUnit = unit
                    return plate
                end
            end
            -- The plate event can arrive before the soft target token resolves.
            for _, candidate in pairs(C_NamePlate.GetNamePlates()) do
                if IsVisiblePlate(candidate) and candidate.GetUnit then
                    local unit = candidate:GetUnit()
                    if IsReadable(unit, "string") and GetGUID(unit) == guid then
                        plateUnit = unit
                        return candidate
                    end
                end
            end
        end
    end

    local function RefreshTarget(checkExistingPlates)
        if not activeValues or not CanDisplay() then
            return
        end
        local guid = GetInteractionGUID()
        local objectID = GetObjectID(guid)
        if guid ~= selectedGUID then
            ClearTarget()
            selectedGUID = guid
            checkedQuestGUID = nil
            skipSelection = not Restore(objectCVars)
        end
        if not guid or skipSelection then
            return
        end

        readCursor = readCursor or CreateCursorReader(events)
        local cursorCategory, blocked = readCursor(target)
        local plate
        if guid ~= checkedQuestGUID then
            checkedQuestGUID = guid
            isQuestObject = HasLearnedQuest(questObjects[objectID]) or HasNativeQuest(target)
            if not isQuestObject and next(questNames) then
                local name = GetObjectName(target)
                if not name then
                    plate = FindPlate(guid, checkExistingPlates)
                    local unit = plate and plate.GetUnit and plate:GetUnit()
                    if IsReadable(unit, "string") and unit ~= target and GetGUID(unit) == guid then
                        name = GetObjectName(unit)
                    end
                end
                isQuestObject = name and HasLearnedQuest(questNames[name])
            end
            if not isQuestObject and plateUnit and GetGUID(plateUnit) == guid then
                isQuestObject = readCursor(plateUnit) == "quests" or HasNativeQuest(plateUnit)
            end
        end
        local category = (isQuestObject or cursorCategory == "quests") and "quests"
            or IsGathering(cursorCategory) and cursorCategory
            or objectCategories[objectID] or cursorCategory or "other"
        if not settings[category] then
            ClearTarget()
            Restore(objectCVars)
            return
        end

        ticker = ticker or C_Timer.NewTicker(glintStyle.refreshSeconds, function() RefreshTarget() end)
        local usable = IsTrue(UnitIsInInteractRange(target)) and blocked == false
        if IsGathering(category) and settings.auto and not (usable and cursorCategory == category) then
            HideGlint()
            if objectPrepared then
                objectPrepared, plateDeadline, attachedPlate, attachedUnit = nil, nil, nil, nil
                if not Restore(objectCVars) then
                    skipSelection = true
                    ClearTarget()
                end
            end
            return
        end

        plate = plate or FindPlate(guid, checkExistingPlates or (objectPrepared and not attachedPlate))
        if plate then
            plateDeadline = nil
            local unit = plate.GetUnit and plate:GetUnit()
            attachedUnit = IsReadable(unit, "string") and unit or plateUnit
        end
        if not plate and not objectPrepared then
            -- The client may need the object-icon flag to supply an anchor. Hide the icon before enabling it.
            if UseValue(iconSize, "0") and UseValue(objectIcon, "1") and UseValue(interactionPlate, "1") then
                objectPrepared = true
                plateDeadline = GetTime() + glintStyle.plateWaitSeconds
            else
                SkipSelection()
            end
            return
        end
        if not plate then
            if not plateDeadline or GetTime() >= plateDeadline then
                SkipSelection(plateDeadline)
            end
            return
        end

        if not glint then
            glint, particles = CreateGlint()
        end
        if attachedPlate ~= plate then
            attachedPlate = plate
            glint:SetParent(plate)
            glint:ClearAllPoints()
            glint:SetPoint("CENTER", plate, "CENTER", 0, glintStyle.anchorOffsetY)
        end
        local colour = addon.GetLootSparkleColour(settings, category)
        if appliedColour ~= colour then
            appliedColour = colour
            for _, particle in ipairs(particles) do
                particle.glow:SetVertexColor(colour.r, colour.g, colour.b)
                particle.core:SetVertexColor(colour.r, colour.g, colour.b)
                particle.core:SetShown(colour ~= NORMAL_FONT_COLOR)
            end
        end
        glint:SetAlpha(usable and 1 or glintStyle.dimAlpha)
        glint:Show()
    end

    local function Reconcile()
        if not CanDisplay() then
            Stop()
            return
        end
        if not activeValues then
            if not Restore(managedCVars) then
                return
            end
            local mode = ReadCVar(interactMode)
            if not CanUseInteract(mode) and not UseValue(interactMode, tostring(Enum.SoftTargetEnableFlags.Any)) then
                interactWriteFailed = true
                Stop()
                return
            end
            interactWriteFailed = false
            -- The client selects the target at its own maximum range.
            UseValue(onlyInRange, "0")
            activeValues = {}
            for _, name in ipairs(managedCVars) do
                activeValues[name] = ReadCVar(name)
            end
        end
        RefreshTarget(true)
    end

    local function QueuePlateRefresh(unit)
        if not CanDisplay() or not IsReadable(unit, "string") then
            return
        end
        local guid = GetInteractionGUID()
        local unitGUID = GetGUID(unit)
        if not guid or (unitGUID and unitGUID ~= guid) then
            return
        end

        -- A CVar write can create the plate before its unit token is ready.
        C_Timer.After(0, function()
            if not activeValues or not CanDisplay() or GetInteractionGUID() ~= guid or GetGUID(unit) ~= guid then
                return
            end
            plateUnit = unit
            checkedQuestGUID = nil
            if skipSelection == "latePlate" then
                if not FindPlate(guid) or not Restore(objectCVars) then
                    return
                end
                skipSelection = nil
            end
            RefreshTarget()
        end)
    end

    local function HookSettings()
        if not settingsPanel and SettingsPanel then
            settingsPanel = SettingsPanel
            settingsPanel:HookScript("OnShow", Stop)
            settingsPanel:HookScript("OnHide", Reconcile)
            events:UnregisterEvent("ADDON_LOADED")
        end
    end

    local function RememberQuests(lookup, key, quests)
        if not key then
            return false
        end
        local known = lookup[key] or {}
        lookup[key] = known
        local changed = false
        for id in pairs(quests) do
            if not known[id] then
                known[id] = true
                changed = true
            end
        end
        return changed
    end

    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Object, function(tooltip, data)
        if tooltip ~= GameTooltip or not CanDisplay() or tooltip:IsForbidden() then
            return
        end
        local quests = GetTooltipQuests(data)
        if not quests or issecretvalue(data.guid) or issecretvalue(data.id) then
            return
        end

        local guid = IsReadable(data.guid, "string") and data.guid or GetGUID("mouseover")
        local objectID = GetObjectID(guid)
        if guid and not objectID then
            return
        end
        if not objectID and IsReadable(data.id, "number") and data.id == GetObjectID(GetInteractionGUID()) then
            objectID = data.id
        end
        local firstLine = data.lines[1]
        local name = IsReadable(firstLine, "table") and firstLine.leftText
        name = IsReadable(name, "string") and name ~= "" and name or nil

        local learnedID = RememberQuests(questObjects, objectID, quests)
        local learnedName = RememberQuests(questNames, name, quests)
        if (learnedID or learnedName) and not questRefreshQueued then
            questRefreshQueued = true
            -- Apply any changes after the native tooltip has finished rendering.
            C_Timer.After(0, function()
                questRefreshQueued = nil
                checkedQuestGUID = nil
                RefreshTarget(true)
            end)
        end
    end)

    local watchedCVars = {}
    for _, name in ipairs(managedCVars) do
        watchedCVars[name:lower()] = name
    end
    for _, event in ipairs({
        "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "PLAYER_LOGOUT",
        "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_SOFT_INTERACT_CHANGED",
        "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "QUEST_LOG_UPDATE", "CVAR_UPDATE", "GAME_PAD_ACTIVE_CHANGED",
    }) do
        events:RegisterEvent(event)
    end
    HookSettings()
    events:SetScript("OnEvent", function(_, event, unit, newTarget)
        if event == "NAME_PLATE_UNIT_ADDED" then
            QueuePlateRefresh(unit)
            return
        elseif writing then
            return
        end
        if event == "ADDON_LOADED" then
            HookSettings()
            Reconcile()
        elseif event == "PLAYER_ENTERING_WORLD" then
            outdoors = not IsInInstance()
            inCombat = InCombatLockdown()
            Reconcile()
        elseif event == "PLAYER_LEAVING_WORLD" or event == "PLAYER_LOGOUT" then
            Stop()
            outdoors = false
        elseif event == "PLAYER_REGEN_DISABLED" then
            inCombat = true
            Stop()
        elseif event == "PLAYER_REGEN_ENABLED" then
            inCombat = false
            Reconcile()
        elseif event == "GAME_PAD_ACTIVE_CHANGED" then
            Reconcile()
        elseif event == "CVAR_UPDATE" and IsReadable(unit, "string") then
            local name = unit:lower()
            local changed = watchedCVars[name]
            if activeValues and changed then
                local current = ReadCVar(changed)
                if current and current ~= activeValues[changed] then
                    yielded = true
                    Stop()
                end
            elseif changed == interactMode and not yielded then
                Reconcile()
            elseif name == interactRange:lower() then
                RefreshTarget()
            end
        elseif CanDisplay() then
            if event == "PLAYER_SOFT_INTERACT_CHANGED" then
                interactionGUID = IsReadable(newTarget, "string") and GetObjectID(newTarget) and newTarget or nil
            elseif event == "QUEST_LOG_UPDATE" then
                checkedQuestGUID = nil
            end
            if not activeValues then
                if event == "PLAYER_SOFT_INTERACT_CHANGED" and (interactionGUID or CanUseInteract(ReadCVar(interactMode))) then
                    Reconcile()
                end
                return
            end
            if event == "NAME_PLATE_UNIT_REMOVED" and IsReadable(unit, "string") then
                if unit ~= attachedUnit and unit ~= plateUnit then
                    return
                end
                plateUnit = nil
                HideGlint()
                attachedPlate, attachedUnit = nil, nil
                if selectedGUID and GetInteractionGUID() == selectedGUID then
                    plateDeadline = GetTime() + glintStyle.plateWaitSeconds
                else
                    SkipSelection()
                end
                return
            end
            RefreshTarget(event == "PLAYER_SOFT_INTERACT_CHANGED")
        end
    end)

    return {
        Refresh = function()
            hasFilters = HasFilters(settings)
            if previouslyEnabled ~= settings.enabled then
                previouslyEnabled = settings.enabled
                yielded, interactWriteFailed = false, false
            end
            Reconcile()
        end,
        NeedsInteractKey = function()
            if not hasFilters or not outdoors or inCombat or InCombatLockdown() then
                return false
            end
            local mode, _, writable = ReadCVar(interactMode)
            return not CanUseInteract(mode) and (not writable or interactWriteFailed == true)
        end,
    }
end

