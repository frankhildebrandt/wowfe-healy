local _, ns = ...
local records = {}
local hiddenParent
local desiredHidden = false
local applying = false

local function IsForbidden(frame)
    return frame.IsForbidden and frame:IsForbidden()
end

local function GetHiddenParent()
    if not hiddenParent then
        hiddenParent = CreateFrame("Frame", nil, UIParent)
        -- Keep implicit parent-relative layout and effective UI scale unchanged.
        hiddenParent:SetAllPoints(UIParent)
        hiddenParent:EnableMouse(false)
        hiddenParent:Hide()
    end
    return hiddenParent
end

local function Track(frame, kind)
    local record = records[frame]
    if not record then
        record = {frame = frame, kind = kind, hidden = false}
        records[frame] = record
        hooksecurefunc(frame, "SetParent", function(_, parent)
            if applying or not record.hidden or not desiredHidden or parent == hiddenParent then return end
            -- Respect a later native/addon parent choice when restoring, while
            -- keeping the replaced frames behind the hidden ancestor for now.
            record.parent = parent
            ns.nativeVisibilityPending = true
            if not InCombatLockdown() then ns.SetNativeFramesHidden(true) end
        end)
    end
    return record
end

local function RestoreShown(frame, shown)
    if frame.SetShown then frame:SetShown(shown)
    elseif shown then frame:Show()
    else frame:Hide() end
end

function ns.SetNativeFramesHidden(hidden)
    if type(hidden) ~= "boolean" then return false end
    desiredHidden = hidden
    if InCombatLockdown() then
        ns.nativeVisibilityPending = true
        return false
    end

    local complete = true
    applying = true
    if hidden then
        local roots = {}
        if PartyFrame then roots[#roots + 1] = {frame = PartyFrame, kind = "party"}
        else complete = false end
        if CompactRaidFrameContainer then roots[#roots + 1] = {frame = CompactRaidFrameContainer, kind = "raid"}
        else complete = false end

        for _, root in ipairs(roots) do
            local frame = root.frame
            if IsForbidden(frame) then
                complete = false
            else
                local record = Track(frame, root.kind)
                if not record.hidden then
                    record.parent = frame:GetParent()
                    record.shown = frame:IsShown()
                end
                local parent = GetHiddenParent()
                if frame:GetParent() ~= parent then frame:SetParent(parent) end
                record.hidden = true
            end
        end
    else
        local restoredParty, restoredRaid = false, false
        for _, record in pairs(records) do
            if record.hidden then
                local frame = record.frame
                if IsForbidden(frame) then
                    complete = false
                else
                    record.hidden = false
                    frame:SetParent(record.parent)
                    if record.kind == "party" then
                        -- ShouldShow() chooses portrait style only. The common
                        -- root must also be visible when compact party is used.
                        frame:Show()
                        restoredParty = true
                    else
                        RestoreShown(frame, record.shown)
                        if frame.UpdateShownState then frame:UpdateShownState() end
                        restoredRaid = true
                    end
                end
            end
        end
        if restoredParty then
            if PartyFrame and not IsForbidden(PartyFrame) and PartyFrame.UpdatePartyFrames then
                PartyFrame:UpdatePartyFrames()
            end
            if CompactPartyFrame and not IsForbidden(CompactPartyFrame) then
                if CompactPartyFrame.UpdateVisibility then CompactPartyFrame:UpdateVisibility() end
                if CompactPartyFrame.RefreshMembers then CompactPartyFrame:RefreshMembers() end
            end
        end
        if restoredRaid and CompactRaidFrameManager_UpdateShown then
            CompactRaidFrameManager_UpdateShown()
        end
    end
    applying = false
    ns.nativeVisibilityPending = not complete
    return complete
end
