std = "lua51"
-- Bundled third-party libraries are linted upstream, not here.
exclude_files = { "TomeOfVengeance/Libs/**" }
max_line_length = false
-- WoW callbacks and hook stubs have fixed signatures, so unused arguments are expected.
unused_args = false

globals = {
  "TomeOfVengeanceDB",
  "TomeOfVengeancePacks", -- Data-only registry supplied by optional player-installed packs.
  "SLASH_TOMEOFVENGEANCE1",
  "SLASH_TOMEOFVENGEANCE2",
  "SlashCmdList",
  "StaticPopupDialogs",
  "TomeOfVengeance_OnCompartmentClick",
}

read_globals = {
  "bit", "WOW_PROJECT_ID", "WOW_PROJECT_MAINLINE", "GetClientDisplayExpansionLevel",
  "GetBuildInfo", "Screenshot", "UnitGUID", "UnitName", "GetRealmName", "UnitFactionGroup",
  "GetPlayerInfoByGUID", "UnitIsVisible", "UnitLevel", "GetGuildInfo", "IsInInstance",
  "GetRealZoneText", "GetSubZoneText", "time", "GetTime", "issecretvalue",
  "PlaySoundFile", "C_UIFileAsset", "LibStub", "PlaySound", "SOUNDKIT", "CreateFrame", "Ambiguate", "UnitIsPlayer", "UnitCanAttack",
  "CombatLogGetCurrentEventInfo", "StaticPopup_Show", "hooksecurefunc", "StartDuel", "C_Secrets", "C_DeathRecap", "GetDeathRecapLink", "C_Timer",
  "UISpecialFrames", "RAID_CLASS_COLORS", "C_CreatureInfo", "LOCALIZED_CLASS_NAMES_MALE",
  "Settings", "Minimap", "GameTooltip", "GetCursorPosition", "date",
  "UIParent", "GameFontNormal", "CreateFont", "_G",
  "QuestTitleFont", "BackdropTemplateMixin", "CLASS_ICON_TCOORDS",
  "C_ChatInfo", "Enum", "IsInGroup", "IsInRaid", "LE_PARTY_CATEGORY_HOME", "LE_PARTY_CATEGORY_INSTANCE",
  "GetNumGroupMembers", "UnitIsInMyGuild", "UnitIsGroupLeader", "UnitIsGroupAssistant",
  "C_PvP", "GetNumBattlefieldScores", "GetBattlefieldScore", "RequestBattlefieldScoreData",
  "GetServerTime", "GetNormalizedRealmName", "SendChatMessage",
  "C_NamePlate", "GetPVPSessionStats", "UnitIsDeadOrGhost", "C_Texture", "RACE_ICON_TCOORDS", "C_XMLUtil", "ScrollUtil", "MenuUtil",
  "UIDropDownMenu_Initialize", "UIDropDownMenu_AddButton", "UIDropDownMenu_SetSelectedValue",
  "UIDropDownMenu_SetText", "UIDropDownMenu_SetWidth",
}
