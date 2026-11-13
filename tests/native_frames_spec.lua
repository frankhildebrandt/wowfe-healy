-- Reversible suppression of native roots behind a real hidden ancestor.
local passed, failed = 0, 0
local function equal(actual, expected, context)
    if actual ~= expected then
        error((context or "value") .. ": expected " .. tostring(expected)
            .. ", got " .. tostring(actual), 2)
    end
end
local function test(name, callback)
    local ok, message = pcall(callback)
    if ok then passed = passed + 1; print("PASS " .. name)
    else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(message)) end
end

local function setup()
    local env = {combat = false, framesCreated = 0, mutations = 0, hooks = 0,
        updates = 0, compactUpdates = 0, compactRefreshes = 0, managerUpdates = 0}
    function env:frame(name, parent, shown)
        local frame = {debugName = name, parent = parent, shown = shown ~= false, forbidden = false,
            width = 1920, height = 1080, scale = 1, points = {{"TOPLEFT", parent, "TOPLEFT", 80, -50}}}
        function frame:IsForbidden() return self.forbidden end
        function frame:GetParent() assert(not self.forbidden); return self.parent end
        function frame:IsShown() assert(not self.forbidden); return self.shown end
        function frame:IsVisible()
            return self.shown and (not self.parent or self.parent:IsVisible())
        end
        function frame:GetEffectiveScale()
            return self.scale * (self.parent and self.parent:GetEffectiveScale() or 1)
        end
        function frame:SetParent(value)
            assert(not self.forbidden, "forbidden native root mutated")
            assert(not env.combat, "protected native root reparented during combat")
            env.mutations = env.mutations + 1
            self.parent = value
        end
        function frame:Show() self.shown = true; env.mutations = env.mutations + 1 end
        function frame:Hide() self.shown = false; env.mutations = env.mutations + 1 end
        function frame:SetShown(value) if value then self:Show() else self:Hide() end end
        function frame:SetAllPoints(relative)
            self.allPoints = relative
            self.width, self.height = relative.width, relative.height
            env.mutations = env.mutations + 1
        end
        function frame:EnableMouse(value) self.mouseEnabled = value; env.mutations = env.mutations + 1 end
        function frame:SetAlpha() error("transparent native roots would leave ghost clicks") end
        function frame:SetAttribute() error("native secure attributes must remain unchanged") end
        function frame:SetScript() error("native scripts must not be overwritten") end
        function frame:SetScale() error("native root scale must remain unchanged") end
        function frame:CanReceiveClick() return self:IsVisible() end
        return frame
    end
    UIParent = env:frame("UIParent", nil, true)
    UIParent.scale = 0.9
    PartyFrame = env:frame("PartyFrame", UIParent)
    CompactPartyFrame = env:frame("CompactPartyFrame", PartyFrame)
    CompactRaidFrameContainer = env:frame("CompactRaidFrameContainer", UIParent)
    PlayerFrame = env:frame("PlayerFrame", UIParent)
    function PartyFrame:ShouldShow() return not env.compactStyle end
    function PartyFrame:UpdatePartyFrames() env.updates = env.updates + 1 end
    function CompactPartyFrame:UpdateVisibility() env.compactUpdates = env.compactUpdates + 1 end
    function CompactPartyFrame:RefreshMembers() env.compactRefreshes = env.compactRefreshes + 1 end
    CompactRaidFrameManager_UpdateShown = function() env.managerUpdates = env.managerUpdates + 1 end
    InCombatLockdown = function() return env.combat end
    CreateFrame = function(kind, name, parent)
        assert(not env.combat, "hidden ancestor created in combat")
        env.framesCreated = env.framesCreated + 1
        local frame = env:frame("HiddenAncestor", parent)
        env.ancestor = frame
        return frame
    end
    hooksecurefunc = function(object, method, callback)
        assert(not env.combat, "native hook installed in combat")
        equal(method, "SetParent")
        assert(not object.forbidden, "forbidden native root hooked")
        env.hooks = env.hooks + 1
        local original = object[method]
        object[method] = function(...)
            original(...)
            callback(...)
        end
    end
    RegisterStateDriver = function() error("existing native visibility driver must not be replaced") end
    UnregisterStateDriver = RegisterStateDriver
    local ns = {}
    assert(loadfile("Healy/NativeFrames.lua"))("Healy", ns)
    return ns, env
end

test("both native group roots become genuinely invisible and cannot intercept healing clicks", function()
    local ns, env = setup()
    equal(ns.SetNativeFramesHidden(true), true)
    equal(PartyFrame:GetParent(), env.ancestor)
    equal(CompactRaidFrameContainer:GetParent(), env.ancestor)
    equal(env.ancestor:GetParent(), UIParent)
    equal(env.ancestor:IsShown(), false)
    equal(PartyFrame:IsVisible(), false)
    equal(CompactPartyFrame:IsVisible(), false)
    equal(CompactRaidFrameContainer:IsVisible(), false)
    equal(PartyFrame:CanReceiveClick(), false)
    equal(CompactPartyFrame:CanReceiveClick(), false)
    equal(CompactRaidFrameContainer:CanReceiveClick(), false)
    equal(PlayerFrame:IsVisible(), true)
    equal(PlayerFrame:GetParent(), UIParent)
    equal(ns.nativeVisibilityPending, false)
end)

test("native Show calls in combat cannot escape the hidden ancestor", function()
    local ns, env = setup()
    ns.SetNativeFramesHidden(true)
    env.combat = true
    PartyFrame:Show()
    CompactPartyFrame:Show()
    CompactRaidFrameContainer:Show()
    equal(PartyFrame:IsShown(), true, "native code may still consider its own root shown")
    equal(PartyFrame:IsVisible(), false)
    equal(CompactPartyFrame:CanReceiveClick(), false)
    equal(CompactRaidFrameContainer:IsVisible(), false)
    equal(env.ancestor:IsShown(), false)
end)

test("hidden ancestor retains UI dimensions and effective scale without moving native anchors", function()
    local ns, env = setup()
    local partyPoints = PartyFrame.points
    local raidPoints = CompactRaidFrameContainer.points
    local partyScale = PartyFrame:GetEffectiveScale()
    local raidScale = CompactRaidFrameContainer:GetEffectiveScale()
    ns.SetNativeFramesHidden(true)
    equal(env.ancestor.allPoints, UIParent)
    equal(env.ancestor.width, UIParent.width)
    equal(env.ancestor.height, UIParent.height)
    equal(PartyFrame:GetEffectiveScale(), partyScale)
    equal(CompactRaidFrameContainer:GetEffectiveScale(), raidScale)
    equal(PartyFrame.points, partyPoints)
    equal(CompactRaidFrameContainer.points, raidPoints)
    ns.SetNativeFramesHidden(false)
    equal(PartyFrame.points, partyPoints)
    equal(CompactRaidFrameContainer.points, raidPoints)
end)

test("repeated hides reuse one ancestor and do not install duplicate hooks or reparent roots", function()
    local ns, env = setup()
    ns.SetNativeFramesHidden(true)
    local mutations = env.mutations
    for _ = 1, 6 do equal(ns.SetNativeFramesHidden(true), true) end
    equal(env.framesCreated, 1)
    equal(env.hooks, 2)
    equal(env.mutations, mutations)
    equal(ns.nativeVisibilityPending, false, "own reparenting must not queue itself")
end)

test("restoring compact style shows the common root even when portrait ShouldShow is false", function()
    local ns, env = setup()
    env.compactStyle = true
    PartyFrame:Hide()
    equal(PartyFrame:ShouldShow(), false)
    ns.SetNativeFramesHidden(true)
    equal(ns.SetNativeFramesHidden(false), true)
    equal(PartyFrame:GetParent(), UIParent)
    equal(CompactRaidFrameContainer:GetParent(), UIParent)
    equal(PartyFrame:IsShown(), true)
    equal(CompactPartyFrame:IsVisible(), true)
    equal(env.updates, 1)
    equal(env.compactUpdates, 1)
    equal(env.compactRefreshes, 1)
    equal(env.managerUpdates, 1)
    local mutations = env.mutations
    ns.SetNativeFramesHidden(false)
    equal(env.mutations, mutations, "already restored roots require no writes")
end)

test("raid restoration preserves its original shown state and original custom parent", function()
    local ns, env = setup()
    local custom = env:frame("CustomRaidParent", UIParent)
    CompactRaidFrameContainer:SetParent(custom)
    CompactRaidFrameContainer:Hide()
    ns.SetNativeFramesHidden(true)
    CompactRaidFrameContainer:Show()
    ns.SetNativeFramesHidden(false)
    equal(CompactRaidFrameContainer:GetParent(), custom)
    equal(CompactRaidFrameContainer:IsShown(), false)
    equal(PlayerFrame:GetParent(), UIParent)
end)

test("combat defers initial suppression and later restoration without any UI mutation", function()
    local ns, env = setup()
    env.combat = true
    equal(ns.SetNativeFramesHidden(true), false)
    equal(ns.nativeVisibilityPending, true)
    equal(env.framesCreated, 0)
    equal(env.hooks, 0)
    equal(env.mutations, 0)
    equal(PartyFrame:GetParent(), UIParent)
    env.combat = false
    ns.SetNativeFramesHidden(true)
    local mutations = env.mutations
    env.combat = true
    equal(ns.SetNativeFramesHidden(false), false)
    equal(ns.nativeVisibilityPending, true)
    equal(env.mutations, mutations)
    equal(PartyFrame:IsVisible(), false)
    env.combat = false
    equal(ns.SetNativeFramesHidden(false), true)
    equal(PartyFrame:GetParent(), UIParent)
    equal(ns.nativeVisibilityPending, false)
end)

test("roots loaded later are hidden on retry and restore without duplicate tracking", function()
    local ns, env = setup()
    local party, raid = PartyFrame, CompactRaidFrameContainer
    PartyFrame, CompactRaidFrameContainer = nil, nil
    equal(ns.SetNativeFramesHidden(true), false)
    equal(ns.nativeVisibilityPending, true)
    equal(env.framesCreated, 0)
    PartyFrame = party
    equal(ns.SetNativeFramesHidden(true), false)
    equal(party:IsVisible(), false)
    equal(ns.nativeVisibilityPending, true)
    CompactRaidFrameContainer = raid
    equal(ns.SetNativeFramesHidden(true), true)
    equal(raid:IsVisible(), false)
    equal(env.framesCreated, 1)
    equal(env.hooks, 2)
    ns.SetNativeFramesHidden(false)
    equal(party:GetParent(), UIParent)
    equal(raid:GetParent(), UIParent)
end)

test("third-party parent changes are rehidden without recursion and become the restore target", function()
    local ns, env = setup()
    ns.SetNativeFramesHidden(true)
    local custom = env:frame("LaterAddonParent", UIParent)
    PartyFrame:SetParent(custom)
    equal(PartyFrame:GetParent(), env.ancestor, "suppression reasserted outside combat")
    equal(PartyFrame:IsVisible(), false)
    equal(ns.nativeVisibilityPending, false)
    equal(env.hooks, 2)
    ns.SetNativeFramesHidden(false)
    equal(PartyFrame:GetParent(), custom, "new native parent preference preserved")
    equal(PartyFrame:IsVisible(), true)
end)

test("a forbidden root is never read or moved while accessible roots can still be hidden", function()
    local ns, env = setup()
    PartyFrame.forbidden = true
    equal(ns.SetNativeFramesHidden(true), false)
    equal(ns.nativeVisibilityPending, true)
    equal(env.hooks, 1)
    equal(CompactRaidFrameContainer:IsVisible(), false)
    PartyFrame.forbidden = false
    equal(ns.SetNativeFramesHidden(true), true)
    equal(PartyFrame:IsVisible(), false)
    ns.SetNativeFramesHidden(false)
    equal(PartyFrame:IsVisible(), true)
end)

test("disabling before first activation is a no-op and invalid requests cannot mutate UI", function()
    local ns, env = setup()
    equal(ns.SetNativeFramesHidden(false), true)
    equal(ns.SetNativeFramesHidden("hide"), false)
    equal(ns.SetNativeFramesHidden(nil), false)
    equal(env.framesCreated, 0)
    equal(env.hooks, 0)
    equal(env.mutations, 0)
end)

print(string.format("Native frame tests: %d passed, %d failed", passed, failed))
assert(failed == 0, "native frame test failures: " .. failed)
