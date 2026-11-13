-- Fixtures below are extracted from Blizzard's Forever Shared CUF source.
-- They deliberately retain the real scheduler/full-refresh/SetUnit calls and
-- unsafe prediction arithmetic, so permissive mocks cannot hide this regression.
-- https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_UnitFrame/Shared/CompactUnitFrame.lua
local nativeFixture = [====[
function CompactUnitFrame_OnEvent(self, event, ...)
	-- loot objects shouldn't run all the regular nameplate functions
	if ( self.isLootObject ) then
		CompactUnitFrame_UpdateAll(self);
		return;
	end

	local arg1, arg2, arg3, arg4 = ...;
	if ( event == self.updateAllEvent and (not self.updateAllFilter or self.updateAllFilter(self, event, ...)) ) then
		CompactUnitFrame_UpdateAll(self);
	elseif ( (event == "VARIABLES_LOADED") or (event == "CVAR_UPDATE" and arg1 == "nameplateShowCastBars") ) then
		CompactUnitFrame_SetUnit(self, self.unit); -- Resets cast bar.
	elseif ( event == "PLAYER_ENTERING_WORLD" ) then
		CompactUnitFrame_UpdateAll(self);
	elseif ( event == "PLAYER_TARGET_CHANGED" or event == "PLAYER_SOFT_ENEMY_CHANGED" or event == "PLAYER_SOFT_FRIEND_CHANGED" ) then
		CompactUnitFrame_UpdateSelectionHighlight(self);
		CompactUnitFrame_UpdateName(self);
		CompactUnitFrame_UpdateHealthBorder(self);
		CompactUnitFrame_UpdateWidgetSet(self);
	elseif ( event == "UPDATE_MOUSEOVER_UNIT" ) then
		CompactUnitFrame_UpdateSelectionHighlight(self);
		CompactUnitFrame_UpdateName(self);
	elseif ( event == "PLAYER_LEVEL_UP" ) then
		CompactUnitFrame_UpdateLevel(self, arg1);
	elseif ( event == "PLAYER_ROLES_ASSIGNED" ) then
		CompactUnitFrame_UpdateRoleIcon(self);
	elseif ( event == "PLAYER_LEVEL_CHANGED" ) then
		CompactUnitFrame_UpdatePlayerLevelDiff(self);
	elseif ( event == "READY_CHECK" ) then
		CompactUnitFrame_UpdateReadyCheck(self);
	elseif ( event == "READY_CHECK_FINISHED" ) then
		CompactUnitFrame_FinishReadyCheck(self);
	elseif ( event == "PARTY_MEMBER_DISABLE" or event == "PARTY_MEMBER_ENABLE" ) then	--Alternate power info may now be available.
		CompactUnitFrame_UpdateMaxPower(self);
		CompactUnitFrame_UpdatePower(self);
		CompactUnitFrame_UpdatePowerColor(self);
	elseif (event == "GROUP_JOINED" or event =="GROUP_LEFT") then
		CompactUnitFrame_UpdateAggroHighlight(self);
		CompactUnitFrame_UpdateHealthBorder(self);
		CompactUnitFrame_UpdateHealthColor(self);
	else
		local unitMatches = arg1 == self.unit or arg1 == self.displayedUnit;
		if ( unitMatches ) then
			if ( event == "UNIT_MAXHEALTH" ) then
				CompactUnitFrame_UpdateMaxHealth(self);
				CompactUnitFrame_SetHealthDirty(self);
				CompactUnitFrame_SetHealPredictionDirty(self);
			elseif ( event == "UNIT_HEALTH" ) then
				CompactUnitFrame_SetHealthDirty(self);
				CompactUnitFrame_UpdateStatusText(self);
				CompactUnitFrame_SetHealPredictionDirty(self);
			elseif ( event == "UNIT_MAXPOWER" ) then
				CompactUnitFrame_UpdateMaxPower(self);
				CompactUnitFrame_UpdatePower(self);
			elseif ( event == "UNIT_POWER_UPDATE" ) then
				CompactUnitFrame_UpdatePower(self);
			elseif ( event == "UNIT_DISPLAYPOWER" or event == "UNIT_POWER_BAR_SHOW" or event == "UNIT_POWER_BAR_HIDE" ) then
				CompactUnitFrame_UpdateMaxPower(self);
				CompactUnitFrame_UpdatePower(self);
				CompactUnitFrame_UpdatePowerColor(self);
			elseif ( event == "UNIT_NAME_UPDATE" ) then
				CompactUnitFrame_SetHealthDirty(self);		--This may signify that the unit is a new pet who replaced an old pet, and needs a health update
				CompactUnitFrame_UpdateHealthColor(self);	--This may signify that we now have the unit's class (the name cache entry has been received).
			elseif ( event == "UNIT_LEVEL" ) then
				CompactUnitFrame_UpdateLevel(self);
				CompactUnitFrame_UpdatePlayerLevelDiff(self);
			elseif ( event == "UNIT_THREAT_SITUATION_UPDATE" ) then
				CompactUnitFrame_UpdateAggroHighlight(self);
				CompactUnitFrame_UpdateAggroFlash(self);
				CompactUnitFrame_UpdateHealthBorder(self);
				CompactUnitFrame_UpdateHealthColor(self);
			elseif ( event == "UNIT_THREAT_LIST_UPDATE" ) then
				if ( self.optionTable.considerSelectionInCombatAsHostile ) then
					CompactUnitFrame_UpdateHealthColor(self);
					CompactUnitFrame_UpdateName(self);
				end
				CompactUnitFrame_UpdateAggroHighlight(self);
				CompactUnitFrame_UpdateAggroFlash(self);
				CompactUnitFrame_UpdateHealthBorder(self);
			elseif ( event == "UNIT_CONNECTION" ) then
				--Might want to set the health/mana to max as well so it's easily visible? This happens unless the player is out of AOI.
				CompactUnitFrame_UpdateHealthColor(self);
				CompactUnitFrame_UpdatePowerColor(self);
				CompactUnitFrame_UpdateStatusText(self);
			elseif ( event == "UNIT_HEAL_PREDICTION" ) then
				CompactUnitFrame_SetHealPredictionDirty(self);
			elseif ( event == "UNIT_PET" ) then
				CompactUnitFrame_UpdateAll(self);
			elseif ( event == "READY_CHECK_CONFIRM" ) then
				CompactUnitFrame_UpdateReadyCheck(self);
			elseif ( event == "INCOMING_RESURRECT_CHANGED" ) then
				CompactUnitFrame_UpdateCenterStatusIcon(self);
			elseif ( event == "UNIT_OTHER_PARTY_CHANGED" ) then
				CompactUnitFrame_UpdateCenterStatusIcon(self);
			elseif ( event == "UNIT_ABSORB_AMOUNT_CHANGED" ) then
				CompactUnitFrame_SetHealPredictionDirty(self);
			elseif ( event == "UNIT_HEAL_ABSORB_AMOUNT_CHANGED" ) then
				CompactUnitFrame_SetHealPredictionDirty(self);
			elseif ( event == "PLAYER_FLAGS_CHANGED" ) then
				CompactUnitFrame_UpdateStatusText(self);
			elseif ( event == "UNIT_PHASE" or event == "UNIT_FLAGS" or event == "UNIT_CTR_OPTIONS" ) then
				CompactUnitFrame_UpdateCenterStatusIcon(self);
			elseif ( event == "INCOMING_SUMMON_CHANGED" ) then
				CompactUnitFrame_UpdateCenterStatusIcon(self);
			elseif ( event == "UNIT_IN_RANGE_UPDATE" ) then
				CompactUnitFrame_UpdateInRange(self);
			elseif ( event == "UNIT_DISTANCE_CHECK_UPDATE" ) then
				CompactUnitFrame_UpdateDistance(self);
			elseif ( event == "UNIT_MAX_HEALTH_MODIFIERS_CHANGED") then
				CompactUnitFrame_UpdateTempMaxHPLoss(self, arg2);
			end
		end

		if ( unitMatches or arg1 == "player" ) then
			if ( event == "UNIT_ENTERED_VEHICLE" or event == "UNIT_EXITED_VEHICLE" or event == "PLAYER_GAINS_VEHICLE_DATA" or event == "PLAYER_LOSES_VEHICLE_DATA" ) then
				CompactUnitFrame_UpdateAll(self);
			end
		end
	end
end

function CompactUnitFrame_SetAurasDirty(self)
	self.aurasDirty = true;
	CompactUnitFrame_CheckNeedsUpdate(self);
end

function CompactUnitFrame_SetHealthDirty(self)
	self.healthDirty = true;
	CompactUnitFrame_CheckNeedsUpdate(self);
end

function CompactUnitFrame_SetHealPredictionDirty(self)
	self.healPredictionDirty = true;
	CompactUnitFrame_CheckNeedsUpdate(self);
end

function CompactUnitFrame_CheckNeedsUpdate(self)
	-- Performance optimization to reduce UI update time in large raids:
	-- Avoid having OnUpdate registered unless absolutely necessary to process some deferred or periodic event.
	-- If the frame specifies a custom OnUpdate, assume they always want it called (for now).
	local needsUpdate = self.OnUpdate or self.readyCheckDecay or self.aurasDirty or self.healthDirty or self.healPredictionDirty;
	if (needsUpdate ~= self.needsUpdate) then
		local onUpdate = self.OnUpdate or CompactUnitFrame_OnUpdate;
		self:SetScript("OnUpdate", needsUpdate and onUpdate or nil);
		self.needsUpdate = needsUpdate;
	end
end

function CompactUnitFrame_OnUpdate(self, elapsed)
	CompactUnitFrame_CheckReadyCheckDecay(self, elapsed);

	if self.aurasDirty then
		local forceUpdate = true;
		self.avoidPrivateAuraAnchorChange = true;
		self:UpdatePrivateAuras(forceUpdate);
		self.avoidPrivateAuraAnchorChange = nil;
		self.aurasDirty = false;
	end

	-- This is frequent and expensive, update once per frame at most.
	if self.healthDirty then
		CompactUnitFrame_UpdateHealth(self);
		self.healthDirty = false;
	end

	-- This is frequent and expensive, update once per frame at most.
	if self.healPredictionDirty then
		CompactUnitFrame_UpdateHealPrediction(self);
		self.healPredictionDirty = false;
	end

	CompactUnitFrame_CheckNeedsUpdate(self);
end

function CompactUnitFrame_SetUnit(frame, unit)
	local hideCastBar = not GameRulesUtil.ShouldShowNamePlateCastBar();
	if ( unit ~= frame.unit or frame.hideCastbar ~= hideCastBar ) then
		frame.unit = unit;
		frame.displayedUnit = unit;	--May differ from unit if unit is in a vehicle.
		frame.inVehicle = false;
		frame.readyCheckStatus = nil
		frame.readyCheckDecay = nil;
		frame.isTanking = nil;
		frame.hideCastbar = hideCastBar;
		frame.healthBar.healthBackground = nil;

		frame.aurasDirty = nil;
		frame.healthDirty = nil;
		frame.healPredictionDirty = nil;
		frame.needsUpdate = nil;

		frame:SetAttribute("unit", unit);
		if ( unit ) then
			CompactUnitFrame_RegisterEvents(frame);
		else
			CompactUnitFrame_UnregisterEvents(frame);
		end

		if ( unit and not hideCastBar ) then
			if ( frame.CastBarsContainer ) then
				frame.CastBarsContainer.castBar:SetAndUpdateShowCastbar(true);
				frame.CastBarsContainer.castBar:SetUnit(unit, false, true);
			end
		else
			if ( frame.CastBarsContainer ) then
				frame.CastBarsContainer.castBar:SetAndUpdateShowCastbar(false);
				frame.CastBarsContainer.castBar:SetUnit(nil, nil, nil);
			end
		end

		CompactUnitFrame_UpdateAll(frame);

		frame:UpdatePrivateAuras();

		SecureUnitButton_OnLoad(frame, unit, CompactUnitFrame_OpenMenu);
		-- Arena frames want to set focus when right clicked instead of opening the unit dropdown menu
		if CompactUnitFrame_IsPvpFrame(frame) then
			frame:SetAttribute("*type2", "focus");
		end
	end
end

function CompactUnitFrame_RegisterEvents(frame)
	local onEventHandler = frame.OnEvent or CompactUnitFrame_OnEvent;
	frame:SetScript("OnEvent", onEventHandler);

	CompactUnitFrame_UpdateUnitEvents(frame);

	CompactUnitFrame_CheckNeedsUpdate(frame);
end

function CompactUnitFrame_UpdateUnitEvents(frame)
	local unit = frame.unit;
	local displayedUnit;
	if ( unit ~= frame.displayedUnit ) then
		displayedUnit = frame.displayedUnit;
	end
	frame:RegisterUnitEvent("UNIT_MAXHEALTH", unit, displayedUnit);
	frame:RegisterUnitEvent("UNIT_HEALTH", unit, displayedUnit);
	frame:RegisterUnitEvent("UNIT_MAXPOWER", unit, displayedUnit);
	frame:RegisterUnitEvent("UNIT_POWER_UPDATE", unit, displayedUnit);
	frame:RegisterUnitEvent("UNIT_DISPLAYPOWER", unit, displayedUnit);
	frame:RegisterUnitEvent("UNIT_POWER_BAR_SHOW", unit, displayedUnit);
	frame:RegisterUnitEvent("UNIT_POWER_BAR_HIDE", unit, displayedUnit);
	frame:RegisterUnitEvent("UNIT_NAME_UPDATE", unit, displayedUnit);
	frame:RegisterUnitEvent("UNIT_CONNECTION", unit, displayedUnit);
	frame:RegisterUnitEvent("UNIT_PET", unit, displayedUnit);
	frame:RegisterUnitEvent("UNIT_AURA", unit, displayedUnit);
	frame:RegisterUnitEvent("UNIT_THREAT_SITUATION_UPDATE", unit, displayedUnit);
	frame:RegisterUnitEvent("UNIT_THREAT_LIST_UPDATE", unit, displayedUnit);
	frame:RegisterUnitEvent("UNIT_HEAL_PREDICTION", unit, displayedUnit);
	frame:RegisterUnitEvent("PLAYER_FLAGS_CHANGED", unit, displayedUnit);
	frame:RegisterUnitEvent("UNIT_LEVEL", unit, displayedUnit);
	frame:RegisterUnitEvent("UNIT_OTHER_PARTY_CHANGED", unit, displayedUnit);
	frame:RegisterUnitEvent("UNIT_ABSORB_AMOUNT_CHANGED", unit, displayedUnit);
	frame:RegisterUnitEvent("UNIT_HEAL_ABSORB_AMOUNT_CHANGED", unit, displayedUnit);
	frame:RegisterUnitEvent("UNIT_PHASE", unit, displayedUnit);
	frame:RegisterUnitEvent("UNIT_CTR_OPTIONS", unit, displayedUnit);
	frame:RegisterUnitEvent("UNIT_FLAGS", unit, displayedUnit);
	frame:RegisterUnitEvent("PLAYER_GAINS_VEHICLE_DATA", unit, displayedUnit);
	frame:RegisterUnitEvent("PLAYER_LOSES_VEHICLE_DATA", unit, displayedUnit);
	frame:RegisterUnitEvent("UNIT_MAX_HEALTH_MODIFIERS_CHANGED", unit, displayedUnit);

	-- Only register these while visible since C++ does extra work to send these events while any frame is registered for them.
	if frame:IsVisible() then
		frame:RegisterUnitEvent("UNIT_IN_RANGE_UPDATE", unit, displayedUnit);
		frame:RegisterUnitEvent("UNIT_DISTANCE_CHECK_UPDATE", unit, displayedUnit);
	else
		frame:UnregisterEvent("UNIT_IN_RANGE_UPDATE");
		frame:UnregisterEvent("UNIT_DISTANCE_CHECK_UPDATE");
	end
end

function CompactUnitFrame_OnShow(frame)
	CompactUnitFrame_UpdateUnitEvents(frame);

	if frame.displayedUnit then
		CompactUnitFrame_UpdateInRange(frame);
		CompactUnitFrame_UpdateDistance(frame);
	end

	CompactUnitFrame_OnVisiblityChanged(frame);
end

function CompactUnitFrame_OnHide(frame)
	CompactUnitFrame_UpdateUnitEvents(frame);
	CompactUnitFrame_OnVisiblityChanged(frame);
end

function CompactUnitFrame_UpdateAll(frame)
	if frame.updateAllSetupFunc then
		frame.updateAllSetupFunc(frame, frame.updateAllSetupFuncArg);
	end

	CompactUnitFrame_UpdateInVehicle(frame);
	CompactUnitFrame_UpdateVisible(frame);

	frame.isLootObject = WorldLootObjectExists(frame.displayedUnit);
	if ( frame.isLootObject ) then
		CompactUnitFrame_UpdateLootFrame(frame);
	elseif ( CompactUnitFrame_UnitExists(frame.displayedUnit) ) then
		CompactUnitFrame_UpdateMaxHealth(frame);
		CompactUnitFrame_UpdateTempMaxHPLoss(frame, GetUnitTotalModifiedMaxHealthPercent(frame.displayedUnit))
		CompactUnitFrame_UpdateHealth(frame);
		CompactUnitFrame_UpdateMaxPower(frame);
		CompactUnitFrame_UpdatePower(frame);
		CompactUnitFrame_UpdatePowerColor(frame);
		CompactUnitFrame_UpdateSelectionHighlight(frame);
		CompactUnitFrame_UpdateAggroHighlight(frame);
		CompactUnitFrame_UpdateAggroFlash(frame);
		CompactUnitFrame_UpdateHealthBorder(frame);
		CompactUnitFrame_UpdateInRange(frame);
		CompactUnitFrame_UpdateDistance(frame);
		CompactUnitFrame_UpdateStatusText(frame);
		CompactUnitFrame_UpdateHealPrediction(frame);
		CompactUnitFrame_UpdateRoleIcon(frame);
		CompactUnitFrame_UpdateReadyCheck(frame);
		CompactUnitFrame_UpdateCenterStatusIcon(frame);
		CompactUnitFrame_UpdatePlayerLevelDiff(frame);
		CompactUnitFrame_UpdateWidgetSet(frame);
		CompactUnitFrame_UpdateLevel(frame);
	elseif (UnitIsGameObject(frame.displayedUnit)) then -- Interactable GameObject
		CompactUnitFrame_UpdateName(frame);
		CompactUnitFrame_UpdateInRange(frame);
		CompactUnitFrame_UpdateDistance(frame);
		CompactUnitFrame_UpdateStatusText(frame);
		CompactUnitFrame_UpdateCenterStatusIcon(frame);
		CompactUnitFrame_UpdateWidgetSet(frame);
		CompactUnitFrame_UpdateAggroHighlight(frame);
	end
end

function CompactUnitFrame_UpdateInVehicle(frame)
	local shouldTargetVehicle = UnitHasVehicleUI(frame.unit);
	local unitVehicleToken;

	if ( shouldTargetVehicle ) then
		local raidID = UnitInRaid(frame.unit);
		if ( raidID and not UnitTargetsVehicleInRaidUI(frame.unit) ) then
			shouldTargetVehicle = false;
		end
	end

	if ( shouldTargetVehicle ) then
		local prefix, id, suffix = string.match(frame.unit, "([^%d]+)([%d]*)(.*)")
		unitVehicleToken = prefix.."pet"..id..suffix;
		if ( not CompactUnitFrame_UnitExists(unitVehicleToken) ) then
			shouldTargetVehicle = false;
		end
	end

	if ( shouldTargetVehicle ) then
		if ( not frame.hasValidVehicleDisplay ) then
			frame.hasValidVehicleDisplay = true;
			frame.displayedUnit = unitVehicleToken;
			frame:SetAttribute("unit", frame.displayedUnit);
			CompactUnitFrame_UpdateUnitEvents(frame);
		end
	else
		if ( frame.hasValidVehicleDisplay ) then
			frame.hasValidVehicleDisplay = false;
			frame.displayedUnit = frame.unit;
			frame:SetAttribute("unit", frame.displayedUnit);
			CompactUnitFrame_UpdateUnitEvents(frame);
		end
	end
end

function CompactUnitFrame_UpdateMaxHealth(frame)
	local maxHealth = UnitHealthMax(frame.displayedUnit);
	if ( frame.optionTable.smoothHealthUpdates ) then
		frame.healthBar:SetMinMaxSmoothedValue(0, maxHealth);
	else
		frame.healthBar:SetMinMaxValues(0, maxHealth);
	end

	CompactUnitFrame_SetHealPredictionDirty(frame);
end

function CompactUnitFrame_UpdateHealth(frame)
	local health = UnitHealth(frame.displayedUnit);
	if ( frame.optionTable.smoothHealthUpdates ) then
		if ( frame.newUnit ) then
			frame.healthBar:ResetSmoothedValue(health);
			frame.newUnit = false;
		else
			frame.healthBar:SetSmoothedValue(health);
		end
	else
		frame.healthBar:SetValue(health);
	end
	CompactUnitFrame_UpdateName(frame);
	CompactUnitFrame_UpdateHealthColor(frame);
end

function CompactUnitFrame_UpdateStatusText(frame)
	if ( not frame.statusText ) then
		return;
	end
	if ( not frame.optionTable.displayStatusText ) then
		frame.statusText:Hide();
		return;
	end

	local healthTextOption = CompactUnitFrame_GetOptionHealthText(frame, frame.optionTable);
	if ( not UnitIsConnected(frame.unit) ) then
		frame.statusText:SetText(PLAYER_OFFLINE);
		frame.statusText:Show();
	elseif ( UnitIsDeadOrGhost(frame.displayedUnit) ) then
		frame.statusText:SetText(DEAD);
		frame.statusText:Show();
	elseif ( healthTextOption == "health" ) then
		frame.statusText:SetText(UnitHealth(frame.displayedUnit));
		frame.statusText:Show();
	elseif ( healthTextOption == "losthealth" ) then
		local healthLost = UnitHealthMax(frame.displayedUnit) - UnitHealth(frame.displayedUnit);
		if ( healthLost > 0 ) then
			frame.statusText:SetFormattedText(LOST_HEALTH, healthLost);
			frame.statusText:Show();
		else
			frame.statusText:Hide();
		end
	elseif ( (healthTextOption == "perc") and (UnitHealthMax(frame.displayedUnit) > 0) ) then
		local perc = math.ceil(100 * (UnitHealth(frame.displayedUnit)/UnitHealthMax(frame.displayedUnit)));
		frame.statusText:SetFormattedText("%d%%", perc);
		frame.statusText:Show();
	else
		frame.statusText:Hide();
	end
end

function CompactUnitFrame_UpdateHealPrediction(frame)
	local _, maxHealth = frame.healthBar:GetMinMaxValues();
	local health = frame.healthBar:GetValue();

	if maxHealth <= 0 then
		return;
	end

	if not frame.optionTable.displayHealPrediction then
		if (frame.myHealPrediction) then frame.myHealPrediction:Hide(); end
		if (frame.otherHealPrediction) then frame.otherHealPrediction:Hide(); end
		if (frame.totalAbsorb) then frame.totalAbsorb:Hide(); end
		if (frame.totalAbsorbOverlay) then frame.totalAbsorbOverlay:Hide(); end
		if (frame.overAbsorbGlow) then frame.overAbsorbGlow:Hide(); end
		if (frame.myHealAbsorb) then frame.myHealAbsorb:Hide(); end
		if (frame.myHealAbsorbOverlay) then frame.myHealAbsorbOverlay:Hide(); end
		if (frame.myHealAbsorbLeftShadow) then frame.myHealAbsorbLeftShadow:Hide(); end
		if (frame.myHealAbsorbRightShadow) then frame.myHealAbsorbRightShadow:Hide(); end
		if (frame.overHealAbsorbGlow) then frame.overHealAbsorbGlow:Hide(); end
		return;
	end

	local myIncomingHeal, allIncomingHeal, totalAbsorb, myCurrentHealAbsorb = CompactUnitFrame_GetHealthValues(frame);

	--We don't fill outside the health bar with healAbsorbs.  Instead, an overHealAbsorbGlow is shown.
	if ( health < myCurrentHealAbsorb ) then
		frame.overHealAbsorbGlow:Show();
		myCurrentHealAbsorb = health;
	else
		frame.overHealAbsorbGlow:Hide();
	end

	local customOptions = frame.customOptions;
	local maxHealOverflowRatio = customOptions and customOptions.maxHealOverflowRatio or MAX_INCOMING_HEAL_OVERFLOW;
	--See how far we're going over the health bar and make sure we don't go too far out of the frame.
	if ( health - myCurrentHealAbsorb + allIncomingHeal > maxHealth * maxHealOverflowRatio ) then
		allIncomingHeal = maxHealth * maxHealOverflowRatio - health + myCurrentHealAbsorb;
	end

	local otherIncomingHeal = 0;

	--Split up incoming heals.
	if ( allIncomingHeal >= myIncomingHeal ) then
		otherIncomingHeal = allIncomingHeal - myIncomingHeal;
	else
		myIncomingHeal = allIncomingHeal;
	end

	local overAbsorb = false;
	--We don't fill outside the the health bar with absorbs.  Instead, an overAbsorbGlow is shown.
	if ( health - myCurrentHealAbsorb + allIncomingHeal + totalAbsorb >= maxHealth or health + totalAbsorb >= maxHealth ) then
		if ( totalAbsorb > 0 ) then
			overAbsorb = true;
		end

		if ( allIncomingHeal > myCurrentHealAbsorb ) then
			totalAbsorb = max(0,maxHealth - (health - myCurrentHealAbsorb + allIncomingHeal));
		else
			totalAbsorb = max(0,maxHealth - health);
		end
	end

	if ( overAbsorb ) then
		frame.overAbsorbGlow:Show();
	else
		frame.overAbsorbGlow:Hide();
	end

	local healthTexture = frame.healthBar:GetStatusBarTexture();

	local myCurrentHealAbsorbPercent = myCurrentHealAbsorb / maxHealth;

	local healAbsorbTexture = nil;

	--If allIncomingHeal is greater than myCurrentHealAbsorb, then the current
	--heal absorb will be completely overlayed by the incoming heals so we don't show it.
	if ( myCurrentHealAbsorb > allIncomingHeal ) then
		local shownHealAbsorb = myCurrentHealAbsorb - allIncomingHeal;
		local shownHealAbsorbPercent = shownHealAbsorb / maxHealth;
		local isShowingMyHealAbsorb = false;
		healAbsorbTexture, isShowingMyHealAbsorb = CompactUnitFrameUtil_UpdateFillBar(frame, healthTexture, frame.myHealAbsorb, shownHealAbsorb, -shownHealAbsorbPercent);

		if frame.myHealAbsorbOverlay then
			if isShowingMyHealAbsorb then
				frame.myHealAbsorbOverlay:Show();
			else
				frame.myHealAbsorbOverlay:Hide();
			end
		end

		if frame.myHealAbsorbLeftShadow then
			if isShowingMyHealAbsorb then
				frame.myHealAbsorbLeftShadow:ClearAllPoints();
				frame.myHealAbsorbLeftShadow:SetPoint("TOPLEFT", healAbsorbTexture, "TOPLEFT", 0, 0);
				frame.myHealAbsorbLeftShadow:SetPoint("BOTTOMLEFT", healAbsorbTexture, "BOTTOMLEFT", 0, 0);
				frame.myHealAbsorbLeftShadow:Show();
			else
				frame.myHealAbsorbLeftShadow:Hide();
			end
		end
	else
		if frame.myHealAbsorb then frame.myHealAbsorb:Hide(); end
		if frame.myHealAbsorbLeftShadow then frame.myHealAbsorbLeftShadow:Hide(); end
		if frame.myHealAbsorbOverlay then frame.myHealAbsorbOverlay:Hide(); end
	end

	--Show myIncomingHeal on the health bar.
	local incomingHealsTexture = CompactUnitFrameUtil_UpdateFillBar(frame, healthTexture, frame.myHealPrediction, myIncomingHeal, -myCurrentHealAbsorbPercent);
	--Append otherIncomingHeal on the health bar.
	incomingHealsTexture = CompactUnitFrameUtil_UpdateFillBar(frame, incomingHealsTexture, frame.otherHealPrediction, otherIncomingHeal);

	--Appen absorbs to the correct section of the health bar.
	local appendTexture = nil;
	if ( healAbsorbTexture ) then
		--If there is a healAbsorb part shown, append the absorb to the end of that.
		appendTexture = healAbsorbTexture;
	else
		--Otherwise, append the absorb to the end of the the incomingHeals part;
		appendTexture = incomingHealsTexture;
	end

	local unusedTexture, isShowingTotalAbsorb = CompactUnitFrameUtil_UpdateFillBar(frame, appendTexture, frame.totalAbsorb, totalAbsorb);
	if frame.TotalAbsorbLeftShadow then
		if isShowingTotalAbsorb then
			frame.TotalAbsorbLeftShadow:Show();
		else
			frame.TotalAbsorbLeftShadow:Hide();
		end
	end
end

function CompactUnitFrame_CheckReadyCheckDecay(frame, elapsed)
	if ( frame.readyCheckDecay ) then
		if ( frame.readyCheckDecay > 0 ) then
			frame.readyCheckDecay = frame.readyCheckDecay - elapsed;
		else
			frame.readyCheckDecay = nil;
			CompactUnitFrame_UpdateReadyCheck(frame);
		end
	end
end

function CompactUnitFrame_UpdateInRange(frame)
	if ( not frame.optionTable.fadeOutOfRange ) then
		return;
	end

	local inRange, checkedRange = UnitInRange(frame.displayedUnit);
	local unitOutOfRange = checkedRange and not inRange;
	if frame.outOfRange ~= unitOutOfRange then
		frame.outOfRange = unitOutOfRange; -- Ensure this is assigned before updating center status to prevent IsOutOfRange checks from recursing.
		CompactUnitFrame_UpdateCenterStatusIcon(frame);
	end
end

function CompactUnitFrame_UpdateDistance(frame)
	local distance, checkedDistance = UnitDistanceSquared(frame.displayedUnit);

	if ( checkedDistance ) then
		local inDistance = distance < DISTANCE_THRESHOLD_SQUARED;
		if ( inDistance ~= frame.inDistance ) then
			frame.inDistance = inDistance;
			CompactUnitFrame_UpdateCenterStatusIcon(frame);
		end
	end
end
]====]

local passed, failed = 0, 0
local function equal(actual, expected, label)
    if actual ~= expected then
        error((label or "value") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
    end
end
local function test(name, callback)
    local ok, message = pcall(callback)
    if ok then passed = passed + 1; print("PASS " .. name)
    else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(message)) end
end

local function setup()
    local env = {combat = false, calls = {}, attrs = 0, secret = {}, incoming = 0,
        units = {player = true, party1 = true}, vehicle = false, offline = false, dead = false}
    local function count(key) env.calls[key] = (env.calls[key] or 0) + 1 end
    env.hiddenHealth = setmetatable({}, {
        __le = function() error("attempt to compare secret health") end,
        __lt = function() error("attempt to compare secret health") end,
        __add = function() error("attempt to add secret health") end,
        __sub = function() error("attempt to subtract secret health") end,
        __mul = function() error("attempt to multiply secret health") end,
        __div = function() error("attempt to divide secret health") end,
    })
    env.hiddenMaximum = setmetatable({}, getmetatable(env.hiddenHealth))
    env.secret[env.hiddenHealth], env.secret[env.hiddenMaximum] = true, true
    local function region()
        local item = {shown = false}
        function item:SetMinMaxValues(minimum, maximum) self.minimum, self.maximum = minimum, maximum end
        function item:GetMinMaxValues() return self.minimum or 0, self.maximum or env.hiddenMaximum end
        function item:SetValue(value) self.value = value end
        function item:GetValue() return self.value end
        function item:SetMinMaxSmoothedValue() error("legacy smoothing called") end
        function item:SetSmoothedValue() error("legacy smoothing called") end
        function item:ResetSmoothedValue() error("legacy smoothing called") end
        function item:SetStatusBarColor(...) self.color = {...} end
        function item:SetText(text) self.text = text end
        function item:SetFormattedText() error("legacy health text math reached") end
        function item:Show() self.shown = true end
        function item:Hide() self.shown = false end
        return item
    end
    InCombatLockdown = function() return env.combat end
    issecretvalue = function(value) return env.secret[value] == true end
    UnitHealth = function() return env.hiddenHealth end
    UnitHealthMax = function() return env.hiddenMaximum end
    UnitIsConnected = function() return not env.offline end
    UnitIsDeadOrGhost = function() return env.dead end
    UnitClass = function() return "Druide", env.classToken or "DRUID" end
    UnitExists = function(unit) return env.units[unit] == true end
    UnitIsGameObject = function() return false end
    UnitHasVehicleUI = function() return env.vehicle end
    UnitInRaid = function() return nil end
    UnitTargetsVehicleInRaidUI = function() return true end
    UnitDistanceSquared = function() return 100, true end
    UnitInRange = function() error("restricted range boolean must not enter Lua") end
    WorldLootObjectExists = function() return false end
    GetUnitTotalModifiedMaxHealthPercent = function() return 1 end
    GetReadyCheckTimeLeft = function() return 0 end
    GameRulesUtil = {ShouldShowNamePlateCastBar = function() return false end}
    RAID_CLASS_COLORS = {DRUID = {r = 1, g = 0.5, b = 0}}
    CUF_READY_CHECK_DECAY_TIME, DISTANCE_THRESHOLD_SQUARED = 11, 62500
    DEAD, PLAYER_OFFLINE = "Tot", "Offline"
    CompactUnitFrame_UnitExists = UnitExists
    CompactUnitFrame_GetOptionHealthText = function(card) return card.optionTable.healthText end
    CompactUnitFrame_IsPvpFrame = function() return false end
    CompactUnitFrame_OpenMenu = function() end
    SecureUnitButton_OnLoad = function(card, unit, menu)
        assert(not env.combat, "secure click initialization in combat")
        equal(card.attributes.unit, unit)
        equal(menu, CompactUnitFrame_OpenMenu)
        card.clickUnit = unit
        card.attributes.type1, card.attributes.type2 = "target", "togglemenu"
        count("secureLoad")
    end
    for _, key in ipairs({"UpdateName", "UpdateHealthColor", "UpdateVisible", "UpdateTempMaxHPLoss",
        "UpdateMaxPower", "UpdatePower", "UpdatePowerColor", "UpdateSelectionHighlight", "UpdateAggroHighlight",
        "UpdateAggroFlash", "UpdateHealthBorder", "UpdateRoleIcon", "UpdateReadyCheck", "UpdateCenterStatusIcon",
        "UpdatePlayerLevelDiff", "UpdateWidgetSet", "UpdateLevel", "UpdateLootFrame", "OnVisiblityChanged"}) do
        _G["CompactUnitFrame_" .. key] = function() count(key) end
    end
    CompactUnitFrame_UpdateMaxPower = function(card)
        card.powerBar:SetMinMaxValues(0, env.hiddenMaximum)
        count("UpdateMaxPower")
    end
    CompactUnitFrame_UpdatePower = function(card)
        card.powerBar:SetValue(env.hiddenHealth)
        count("UpdatePower")
    end
    assert(loadstring(nativeFixture))()
    local rawPrediction = CompactUnitFrame_UpdateHealPrediction
    CompactUnitFrame_UpdateHealPrediction = function(...)
        count("legacyPrediction")
        return rawPrediction(...)
    end
    local originals = {prediction = CompactUnitFrame_UpdateHealPrediction,
        event = CompactUnitFrame_OnEvent, update = CompactUnitFrame_OnUpdate,
        all = CompactUnitFrame_UpdateAll, setUnit = CompactUnitFrame_SetUnit}
    local options = {healthText = "perc", pvpHealthText = "losthealth", smoothHealthUpdates = true,
        fadeOutOfRange = true, displayHealPrediction = true, displayStatusText = true}
    local card = {healthBar = region(), powerBar = region(), statusText = region(), scripts = {},
        optionTable = options, attributes = {}, events = {}, unitEvents = {}, readyCheckIcon = region()}
    function card:SetScript(script, callback)
        assert(not env.combat, "protected script mutation in combat")
        self.scripts[script] = callback
    end
    function card:SetAttribute(key, value)
        assert(not env.combat, "protected binding changed in combat")
        env.attrs = env.attrs + 1
        self.attributes[key] = value
    end
    function card:RegisterEvent(event) self.events[event] = true end
    function card:UnregisterEvent(event) self.events[event] = nil end
    function card:RegisterUnitEvent(event, ...) self.unitEvents[event] = {...} end
    function card:IsVisible() return true end
    function card:UpdatePrivateAuras() count("privateAuras") end
    local ns = {RefreshIncomingHeals = function(current)
        equal(current, card)
        env.incoming = env.incoming + 1
    end}
    assert(loadfile("Healy/UnitUpdates.lua"))("Healy", ns)
    env.card, env.originals, env.originalOptions = card, originals, options
    function env:bind() return ns.BindUnitCard(card, "party1") end
    function env:event(event, ...) return card.scripts.OnEvent(card, event, ...) end
    function env:update(elapsed) return card.scripts.OnUpdate(card, elapsed or 0.2) end
    return ns, env
end

test("real native scheduler repeatedly throws before clearing its dirty prediction flag", function()
    local _, env = setup()
    local card = env.card
    card.unit, card.displayedUnit = "party1", "party1"
    card.optionTable.healthText, card.optionTable.smoothHealthUpdates = "none", false
    card.healPredictionDirty = true
    for _ = 1, 2 do
        local ok, message = pcall(env.originals.update, card, 0.2)
        equal(ok, false)
        assert(message:find("compare", 1, true), message)
        equal(card.healPredictionDirty, true)
    end
    equal(env.calls.legacyPrediction, 2)
end)

test("disabling native prediction still throws in the real native full-refresh path", function()
    local _, env = setup()
    local card = env.card
    card.unit, card.displayedUnit = "party1", "party1"
    card.optionTable.healthText, card.optionTable.smoothHealthUpdates = "none", false
    card.optionTable.fadeOutOfRange = false
    card.optionTable.displayHealPrediction = false
    local ok, message = pcall(env.originals.all, card)
    equal(ok, false)
    assert(message:find("compare", 1, true), message)
end)

test("raw native SetUnit also reaches the unsafe full refresh before secure initialization", function()
    local _, env = setup()
    env.card.optionTable.healthText, env.card.optionTable.smoothHealthUpdates = "none", false
    env.card.optionTable.fadeOutOfRange = false
    local ok, message = pcall(env.originals.setUnit, env.card, "party1")
    equal(ok, false)
    assert(message:find("compare", 1, true), message)
    equal(env.calls.secureLoad, nil)
end)

test("binding installs fixed secure clicks and native unit events without legacy prediction", function()
    local _, env = setup()
    equal(env:bind(), true)
    equal(env.card.unit, "party1")
    equal(env.card.displayedUnit, "party1")
    equal(env.card.healyUnit, "party1")
    equal(env.card.attributes.unit, "party1")
    equal(env.card.clickUnit, "party1")
    equal(env.calls.secureLoad, 1)
    equal(env.card.unitEvents.UNIT_HEALTH[1], "party1")
    equal(env.card.unitEvents.UNIT_HEAL_PREDICTION[1], "party1")
    equal(env.card.events.PLAYER_REGEN_ENABLED, true)
    equal(env.card.scripts.OnEvent, env.card.OnEvent)
    equal(env.card.scripts.OnUpdate, env.card.OnUpdate)
    equal(env.card.healthBar.maximum, env.hiddenMaximum)
    equal(env.card.healthBar.value, env.hiddenHealth)
    equal(env.card.powerBar.maximum, env.hiddenMaximum)
    equal(env.card.powerBar.value, env.hiddenHealth)
    equal(env.calls.legacyPrediction, nil)
end)

test("installation uses supported per-card callbacks without replacing any Blizzard global", function()
    local ns, env = setup()
    equal(ns.InstallUnitUpdates(env.card), true)
    equal(CompactUnitFrame_UpdateHealPrediction, env.originals.prediction)
    equal(CompactUnitFrame_OnEvent, env.originals.event)
    equal(CompactUnitFrame_OnUpdate, env.originals.update)
    equal(CompactUnitFrame_UpdateAll, env.originals.all)
    equal(CompactUnitFrame_SetUnit, env.originals.setUnit)
end)

test("repeated installation hardens replaced options without mutating shared native defaults", function()
    local ns, env = setup()
    ns.InstallUnitUpdates(env.card)
    equal(env.originalOptions.healthText, "perc")
    equal(env.originalOptions.smoothHealthUpdates, true)
    env.card.optionTable = env.originalOptions
    ns.InstallUnitUpdates(env.card)
    equal(env.card.optionTable.healthText, "none")
    equal(env.card.optionTable.pvpHealthText, "none")
    equal(env.card.optionTable.smoothHealthUpdates, false)
    equal(env.card.optionTable.fadeOutOfRange, false)
end)

test("native health and heal events schedule only the safe per-card updater in combat", function()
    local _, env = setup()
    env:bind()
    local incoming, attrs = env.incoming, env.attrs
    env.combat = true
    env:event("UNIT_HEALTH", "party1")
    equal(env.card.healthDirty, true)
    equal(env.card.healPredictionDirty, true)
    env:update()
    equal(env.card.healthDirty, false)
    equal(env.card.healPredictionDirty, false)
    equal(env.incoming, incoming + 1)
    equal(env.card.healthBar.value, env.hiddenHealth)
    equal(env.attrs, attrs)
    equal(env.calls.legacyPrediction, nil)
    env:event("UNIT_MAXHEALTH", "party1")
    env:event("UNIT_HEAL_PREDICTION", "party1")
    env:update()
    equal(env.incoming, incoming + 2)
end)

test("ready-check decay and aura flags are consumed without invoking legacy aura or healing renderers", function()
    local _, env = setup()
    env:bind()
    env.card.readyCheckDecay, env.card.aurasDirty = 0.1, true
    env.combat = true
    env:update(0.2)
    env:update(0.2)
    equal(env.card.readyCheckDecay, nil)
    equal(env.card.aurasDirty, false)
    equal(env.calls.privateAuras, nil)
    assert(env.calls.UpdateReadyCheck >= 2)
    equal(env.calls.legacyPrediction, nil)
end)

for _, event in ipairs({"PLAYER_ENTERING_WORLD", "VARIABLES_LOADED", "UNIT_PET",
    "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE", "PLAYER_GAINS_VEHICLE_DATA", "PLAYER_LOSES_VEHICLE_DATA"}) do
    test("native full-refresh event " .. event .. " bypasses UpdateAll during combat", function()
        local _, env = setup()
        env:bind()
        local before = env.incoming
        env.combat = true
        env:event(event, "party1")
        equal(env.incoming, before + 1)
        equal(env.calls.legacyPrediction, nil)
    end)
end

test("nameplate castbar CVar and custom update-all events never re-enter native SetUnit", function()
    local _, env = setup()
    env:bind()
    local before = env.incoming
    env.combat = true
    env:event("CVAR_UPDATE", "nameplateShowCastBars")
    env.card.updateAllEvent = "CUSTOM_REFRESH"
    env:event("CUSTOM_REFRESH")
    equal(env.incoming, before + 2)
    env.card.updateAllFilter = function() return false end
    env:event("CUSTOM_REFRESH")
    equal(env.incoming, before + 2)
    equal(env.calls.secureLoad, 1)
    equal(env.calls.legacyPrediction, nil)
end)

test("foreign unit events do not change a fixed party card", function()
    local _, env = setup()
    env:bind()
    local before = env.incoming
    env.combat = true
    env:event("UNIT_PET", "party2")
    env:event("UNIT_HEALTH", "party2")
    env:event("UNIT_ENTERED_VEHICLE", "party2")
    equal(env.incoming, before)
    equal(env.card.healthDirty, false)
end)

test("vehicle unit attributes defer in combat and rebind native events after combat", function()
    local _, env = setup()
    env:bind()
    env.vehicle, env.units.partypet1 = true, true
    local attrs = env.attrs
    env.combat = true
    env:event("UNIT_ENTERED_VEHICLE", "party1")
    equal(env.card.healyVehiclePending, true)
    equal(env.card.attributes.unit, "party1")
    equal(env.attrs, attrs)
    env.combat = false
    env:event("PLAYER_REGEN_ENABLED")
    equal(env.card.healyVehiclePending, false)
    equal(env.card.displayedUnit, "partypet1")
    equal(env.card.attributes.unit, "partypet1")
    equal(env.card.healyUnit, "party1", "identity remains tied to the fixed group slot")
    equal(env.card.unitEvents.UNIT_HEALTH[2], "partypet1")
    equal(env.calls.legacyPrediction, nil)
end)

test("native vehicle changes request matching aura binding only after protected rebinding is allowed", function()
    local ns, env = setup()
    env:bind()
    env.card.auraDisplay = {unit = "party1"}
    ns.RefreshAuraDisplay = function(display)
        assert(not env.combat, "aura binding refresh before protected vehicle change")
        display.unit = env.card.displayedUnit
    end
    env.vehicle, env.units.partypet1 = true, true
    env.combat = true
    env:event("UNIT_ENTERED_VEHICLE", "party1")
    equal(env.card.auraDisplay.unit, "party1")
    env.combat = false
    env:event("PLAYER_REGEN_ENABLED")
    equal(env.card.auraDisplay.unit, "partypet1")
    equal(env.card.auraDisplay.unit, env.card.attributes.unit)
    env.vehicle = false
    env:event("UNIT_EXITED_VEHICLE", "party1")
    equal(env.card.auraDisplay.unit, "party1")
    equal(env.card.auraDisplay.unit, env.card.attributes.unit)
end)

test("safe native power role ready-check and status partial updates remain functional", function()
    local _, env = setup()
    env:bind()
    local before = env.calls.UpdatePower
    env.combat = true
    env:event("UNIT_POWER_UPDATE", "party1")
    env:event("PLAYER_ROLES_ASSIGNED")
    env:event("READY_CHECK")
    equal(env.calls.UpdatePower, before + 1)
    assert(env.calls.UpdateRoleIcon >= 2)
    env.offline = true
    env:event("UNIT_HEALTH", "party1")
    equal(env.card.statusText.text, "Offline")
    env.offline, env.dead = false, true
    env:event("UNIT_HEALTH", "party1")
    equal(env.card.statusText.text, "Tot")
end)

test("health-color and selection events do not call secret-sensitive legacy color helpers", function()
    local _, env = setup()
    env:bind()
    env.combat = true
    for _, event in ipairs({"UNIT_NAME_UPDATE", "UNIT_CONNECTION", "GROUP_JOINED", "GROUP_LEFT",
        "UNIT_THREAT_SITUATION_UPDATE", "UNIT_THREAT_LIST_UPDATE", "PLAYER_TARGET_CHANGED",
        "PLAYER_SOFT_FRIEND_CHANGED", "PLAYER_SOFT_ENEMY_CHANGED", "UPDATE_MOUSEOVER_UNIT"}) do
        env:event(event, "party1")
    end
    equal(env.calls.UpdateHealthColor, nil)
    equal(env.calls.UpdateAggroHighlight, nil)
    equal(env.calls.UpdateHealthBorder, nil)
    equal(env.calls.UpdateSelectionHighlight, nil)
    equal(env.card.healthBar.color[1], 1)
    equal(env.card.healthBar.color[2], 0.5)
end)

test("secret class data uses a public fallback color rather than indexing a hidden key", function()
    local _, env = setup()
    env.classToken = {}
    env.secret[env.classToken] = true
    env:bind()
    equal(env.card.healthBar.color[1], 0.2)
    equal(env.card.healthBar.color[2], 0.8)
end)

test("native show and hide callbacks update public distance without entering prediction or secret range", function()
    local _, env = setup()
    env:bind()
    env.combat = true
    CompactUnitFrame_OnShow(env.card)
    CompactUnitFrame_OnHide(env.card)
    equal(env.card.inDistance, true)
    equal(env.calls.legacyPrediction, nil)
end)

test("installation and binding defer entirely in combat or for invalid unit tokens", function()
    local ns, env = setup()
    env.combat = true
    equal(ns.InstallUnitUpdates(env.card), false)
    equal(ns.BindUnitCard(env.card, "party1"), false)
    equal(env.attrs, 0)
    equal(env.card.scripts.OnUpdate, nil)
    env.combat = false
    for _, token in ipairs({true, 1, {}, ""}) do equal(ns.BindUnitCard(env.card, token), false) end
    local token = {}
    env.secret[token] = true
    equal(ns.BindUnitCard(env.card, token), false)
    equal(env.attrs, 0)
end)

print(string.format("Unit update tests: %d passed, %d failed", passed, failed))
assert(failed == 0, "unit update tests failed")
