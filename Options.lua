local _, ns = ...
if not ns.Print then return end -- kein Paladin

local L = ns.L

local CHANNELS = {
    { "Master", L["Master"] },
    { "SFX", L["Sound effects"] },
    { "Music", L["Music"] },
    { "Ambience", L["Ambience"] },
    { "Dialog", L["Dialog"] },
}
local ROWS = { { 4, L["3 procs + Windfury"] }, { 3, L["3 procs"] }, { 2, L["2 procs"] }, { 1, L["1 proc"] }, { 0, L["No proc"] } }

local INDENT = 150

local category
local packDrop
local soundDrops = {}

local function Dropdown(parent, width, build)
    local d = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
    d:SetWidth(width)
    d:SetupMenu(function(_, root) build(root) end)
    return d
end

local function PackMenu(root)
    for _, pack in ipairs(ns.PACKS) do
        root:CreateRadio(pack.name,
            function(key) return ns.CurrentPack(ns.db.sounds) == key end,
            function(key)
                ns.UsePack(key)
                for _, drop in ipairs(soundDrops) do drop:GenerateMenu() end
                ns.Test(4)
            end, pack.key)
    end
end

local function SoundMenu(tier)
    local function selected(key) return ns.db.sounds[tier] == key end
    local function choose(key)
        ns.db.sounds[tier] = key
        packDrop:GenerateMenu()
        if key ~= "none" then ns.Test(tier) end
    end
    return function(root)
        root:SetScrollMode(400)
        root:CreateRadio(L["No sound"], selected, choose, "none")
        for _, group in ipairs(ns.GROUPS) do
            root:CreateDivider()
            root:CreateTitle(group.name)
            for _, s in ipairs(group) do root:CreateRadio(s.name, selected, choose, s.key) end
        end
        local lsm = ns.SharedMedia()
        if not lsm then return end
        root:CreateDivider()
        root:CreateTitle(L["Sounds from other addons"])
        for _, name in ipairs(lsm:List("sound")) do
            if name ~= "None" then root:CreateRadio(name, selected, choose, "lsm:" .. name) end
        end
    end
end

function ns.BuildOptions()
    local panel = CreateFrame("Frame")
    panel:Hide()

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightHuge")
    title:SetPoint("TOPLEFT", 10, -16)
    title:SetText("Unsealed Wrath Sounds")

    local info = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    info:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
    info:SetWidth(580)
    info:SetJustifyH("LEFT")
    info:SetText(L["When you hit with another Seal after Seal of Command, each stored Echo rolls for a proc. Choose a sound pack, or set your own sound for each tier."])

    local enable = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    enable:SetPoint("TOPLEFT", info, "BOTTOMLEFT", -4, -12)
    local enableText = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    enableText:SetPoint("LEFT", enable, "RIGHT", 4, 0)
    enableText:SetText(L["Play sounds"])
    enable:SetScript("OnClick", function(self)
        ns.db.enabled = self:GetChecked() and true or false
        ns.Refresh()
    end)

    local function Label(text, y)
        local label = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        label:SetPoint("TOPLEFT", enable, "BOTTOMLEFT", 4, y)
        label:SetText(text)
        return label
    end

    local packLabel = Label(L["Sound pack"], -14)
    packDrop = Dropdown(panel, 260, PackMenu)
    packDrop:SetDefaultText(L["Custom mix"])
    packDrop:SetPoint("LEFT", packLabel, "LEFT", INDENT, 0)

    for i, row in ipairs(ROWS) do
        local tier = row[1]
        local label = Label(row[2], -14 - i * 36)
        local drop = Dropdown(panel, 260, SoundMenu(tier))
        drop:SetPoint("LEFT", label, "LEFT", INDENT, 0)
        soundDrops[i] = drop
        local test = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        test:SetSize(80, 24)
        test:SetPoint("LEFT", drop, "RIGHT", 10, 0)
        test:SetText(L["Test"])
        test:SetScript("OnClick", function() ns.Test(tier) end)
    end

    local label = Label(L["Volume channel"], -14 - (#ROWS + 1) * 36)
    local channel = Dropdown(panel, 260, function(root)
        for _, c in ipairs(CHANNELS) do
            root:CreateRadio(c[2], function(key) return ns.db.channel == key end,
                function(key) ns.db.channel = key end, c[1])
        end
    end)
    channel:SetPoint("LEFT", label, "LEFT", INDENT, 0)

    local talent = Label("", -30 - (#ROWS + 2) * 36)
    panel:SetScript("OnShow", function()
        enable:SetChecked(ns.db.enabled)
        talent:SetText(ns.HasTalent() and ""
            or "|cffff4040" .. L["You do not have Unsealed Wrath right now, so the addon stays silent."] .. "|r")
    end)

    category = Settings.RegisterCanvasLayoutCategory(panel, "Unsealed Wrath Sounds")
    Settings.RegisterAddOnCategory(category)
end

function ns.OpenOptions()
    if InCombatLockdown() then
        ns.Print(L["The options can only be opened after combat."])
        return
    end
    Settings.OpenToCategory(category:GetID())
end
