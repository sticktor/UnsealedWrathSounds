-- Unsealed Wrath Sounds
--
-- Unsealed Wrath (letztes Talent im Vergeltungsbaum): Jeder weiße Treffer speichert ein Echo des
-- aktiven Siegels (max. 3, 15 s). Der nächste weiße Treffer mit einem anderen Siegel verbraucht alle
-- Echos, und jedes Echo würfelt einzeln auf die normale Proc-Chance. Beim Siegel des Befehls sind also
-- 0 bis 3 Procs möglich. Dieses Addon zählt sie und spielt je nach Anzahl einen anderen Sound.
--
-- WoW Forever gibt Addons kein Kampflog, und Buffs sind im Kampf verborgen. Genutzt wird deshalb nur,
-- was offen bleibt:
--   UNIT_SPELLCAST_SUCCEEDED  das eigene Siegel
--   PLAYER_SWING              der eigene Waffenschlag (speichert Echos oder löst sie aus)
--   UNIT_COMBAT               Treffer auf dem Ziel mit Schadensart, aber ohne Betrag und Verursacher
-- Alle Procs einer Auslösung kommen im selben Moment an, zusammen mit dem Treffer des neuen Siegels.
-- Gezählt wird deshalb das Bild (Frame) mit den meisten Heilig-Treffern kurz nach dem Schlag.
--
-- Stufe 4 sind 3 Procs plus Windfury: Der Extraschlag löst das neue Siegel ein zweites Mal aus, und
-- dieser Heilig-Treffer kommt 16 bis 82 ms nach den Procs. Das geht nur bei Siegeln mit eigenem
-- Heiligschaden (Rechtschaffenheit, Furor).

local ADDON, ns = ...
if select(2, UnitClass("player")) ~= "PALADIN" then return end

-- Nach einem Update kennt das Spiel neue Dateien erst nach einem Neustart. Bis dahin gilt Englisch.
ns.L = ns.L or setmetatable({}, { __index = function(_, text) return text end })
local L = ns.L

local TALENT = 1310735
local MAX_STACKS, ECHO_TIME, SEAL_TIME = 3, 15, 30
local HOLY = 2                       -- Schadensart in UNIT_COMBAT
local BEFORE, AFTER = 0.02, 0.10     -- Zeitfenster um den Schlag, in dem Treffer zählen
local WIND_FROM, WIND_TO = 0.012, 0.09 -- so lange nach den Procs zählt ein weiterer Treffer als Windfury
local SETTLE = 0.14                  -- so lange nach dem Schlag wird ausgewertet
local LOG_SIZE = 60

local SEALS = {}
for family, ids in pairs({
    COMMAND       = { 20375, 20915, 20918, 20919, 20920 },
    RIGHTEOUSNESS = { 20154, 21084, 20287, 20288, 20289, 20290, 20291, 20292, 20293 },
    FURY          = { 1311649, 1311656, 20163, 20419, 20421, 20422, 20423 },
    CRUSADER      = { 21082, 20162, 20305, 20306, 20307, 20308 },
    LIGHT         = { 20165, 20347, 20348, 20349 },
    WISDOM        = { 20166, 20356, 20357 },
    JUSTICE       = { 20164 },
}) do
    for _, id in ipairs(ids) do SEALS[id] = family end
end

-- Diese Siegel verursachen bei jedem Treffer selbst Heiligschaden. Der gehört nicht zu den Procs.
local OWN_HIT = { RIGHTEOUSNESS = 1, FURY = 1 }

local DEFAULTS = {
    enabled = true,
    channel = "Master",
    sounds = { [0] = "wow0", [1] = "wow1", [2] = "wow2", [3] = "wow3", [4] = "wow4" },
}
local DB_VERSION = 2                 -- 2: Casino statt Glocken als Grundeinstellung

local issecret = issecretvalue or function() return false end
local GetTime, min, max = GetTime, math.min, math.max
local MAINHAND = Enum.PlayerSwingType and Enum.PlayerSwingType.MainHand or 0

local db
local seal, sealEnds = nil, 0        -- aktives Siegel
local stacks, echoEnds = 0, 0        -- gespeicherte Echos des Befehls
local frames = {}                    -- Treffer auf dem Ziel, je Bild: { t, holy, other }
local pending                        -- Auslösung, die gerade ausgewertet wird
local listening = false
local warned = false

ns.counts = { [0] = 0, 0, 0, 0, 0 }  -- Auslösungen seit dem Einloggen

function ns.Print(text)
    print("|cfff58cbaUnsealed Wrath Sounds:|r " .. text)
end

function ns.HasTalent()
    return (IsPlayerSpell and IsPlayerSpell(TALENT))
        or (C_SpellBook and C_SpellBook.IsSpellKnown and C_SpellBook.IsSpellKnown(TALENT))
        or false
end

-------------------------------------------------------------------------------
--  Sounds
-------------------------------------------------------------------------------
-- Zahlen sind Sounds aus dem Spiel (FileDataID), Texte sind Dateien aus dem Ordner Sounds.
-- Mehrere Einträge klingen gleichzeitig.
ns.GROUPS = {
    { name = "Casino (WoW)",
        { key = "wow4", name = L["Jackpot with fanfare"], 7466955, 7466957, 7467082 },
        { key = "wow3", name = L["Jackpot bell and coins"], 7466955, 7466957 },
        { key = "wow2", name = L["Shower of coins"], 7466957 },
        { key = "wow1", name = L["Cash register"], 7466070 },
        { key = "wow0", name = L["Jackpot lost"], 7466959 },
        { key = "wowbell", name = L["Jackpot bell"], 7466955 },
    },
    { name = L["Slot machine"],
        { key = "slot4", name = L["Mega jackpot"], "slot4" },
        { key = "slot3", name = L["Three reels: jackpot"], "slot3" },
        { key = "slot2", name = L["Two reels"], "slot2" },
        { key = "slot1", name = L["One reel"], "slot1" },
        { key = "slot0", name = L["Blank"], "slot0" },
    },
    { name = L["Bells"],
        { key = "proc4", name = L["Four bells with chord"], "proc4" },
        { key = "proc3", name = L["Three bells with chord"], "proc3" },
        { key = "proc2", name = L["Two bells"], "proc2" },
        { key = "proc1", name = L["One bell"], "proc1" },
        { key = "proc0", name = L["Dull thud"], "proc0" },
    },
}
ns.PACKS = {
    { key = "casino", name = "Casino (WoW)", [0] = "wow0", "wow1", "wow2", "wow3", "wow4" },
    { key = "slot", name = L["Slot machine"], [0] = "slot0", "slot1", "slot2", "slot3", "slot4" },
    { key = "bells", name = L["Bells"], [0] = "none", "proc1", "proc2", "proc3", "proc4" },
}

local BUILTIN = {}
for _, group in ipairs(ns.GROUPS) do
    for _, sound in ipairs(group) do
        for i, file in ipairs(sound) do
            if type(file) == "string" then
                sound[i] = "Interface\\AddOns\\" .. ADDON .. "\\Sounds\\" .. file .. ".wav"
            end
        end
        BUILTIN[sound.key] = sound
    end
end

-- Welches Soundpaket gerade vollständig eingestellt ist, nil bei einer eigenen Mischung.
function ns.CurrentPack(sounds)
    for _, pack in ipairs(ns.PACKS) do
        local same = true
        for tier = 0, 4 do same = same and sounds[tier] == pack[tier] end
        if same then return pack.key end
    end
end

function ns.UsePack(key)
    for _, pack in ipairs(ns.PACKS) do
        if pack.key == key then
            for tier = 0, 4 do db.sounds[tier] = pack[tier] end
        end
    end
end

function ns.SharedMedia()
    return LibStub and LibStub("LibSharedMedia-3.0", true)
end

local function FilesOf(key)
    if BUILTIN[key] then return BUILTIN[key] end
    local name = key:match("^lsm:(.+)$")
    local lsm = name and ns.SharedMedia()
    local file = lsm and lsm:Fetch("sound", name, true)
    return file and { file }
end

local playing = {}

-- Spielt den Sound einer Stufe: 0 bis 3 Procs, 4 = 3 Procs plus Windfury.
-- false = er ließ sich nicht abspielen.
function ns.Play(tier)
    local key = db.sounds[tier]
    if not key or key == "none" then return true end
    for _, handle in ipairs(playing) do StopSound(handle, 200) end
    wipe(playing)
    local played = false
    -- Der Sound eines anderen Addons kann verschwinden, dann kommt der aus der Grundeinstellung.
    for _, file in ipairs(FilesOf(key) or BUILTIN[DEFAULTS.sounds[tier]]) do
        local ok, handle = PlaySoundFile(file, db.channel)
        if ok then
            played = true
            playing[#playing + 1] = handle
        end
    end
    return played
end

-------------------------------------------------------------------------------
--  Auswertung
-------------------------------------------------------------------------------
local function WriteLog(p, result, wind, trace)
    local log = db.log
    log[#log + 1] = ("%s %s stacks=%d result=%s windfury=%s casts=%s hits=%s"):format(
        date("%d.%m. %H:%M:%S"), p.seal, p.stacks, tostring(result), wind and "yes" or "no",
        table.concat(p.casts, "+"), trace)
    while #log > LOG_SIZE do table.remove(log, 1) end
    if db.debug then ns.Print(log[#log]) end
end

local function Resolve()
    local p = pending
    pending = nil
    if not p then return end

    local best, bestTime, trace = 0, 0, {}
    for _, f in ipairs(frames) do
        if f.t >= p.t - BEFORE and f.t <= p.t + AFTER and f.holy > best then
            best, bestTime = f.holy, f.t
        end
        -- fürs Protokoll: Zeit in ms, Heilig-Treffer, andere Treffer
        if f.t >= p.t - 0.2 then
            trace[#trace + 1] = ("%d:%d/%d"):format((f.t - p.t) * 1000, f.holy, f.other)
        end
    end
    trace = table.concat(trace, ",")

    -- Fehlt sogar der eigene Treffer des Siegels, ging der Schlag daneben und die Echos bleiben.
    local own = OWN_HIT[p.seal] or 0
    if best < own then
        WriteLog(p, "miss", false, trace)
        return
    end

    local procs = min(p.stacks, max(0, best - own))
    local wind = false
    if own > 0 then
        for _, f in ipairs(frames) do
            local gap = f.t - bestTime
            wind = wind or (f.holy > 0 and gap >= WIND_FROM and gap <= WIND_TO)
        end
    end
    local tier = (procs == MAX_STACKS and wind) and 4 or procs
    stacks = 0
    ns.counts[tier] = ns.counts[tier] + 1
    WriteLog(p, tier, wind, trace)
    ns.Play(tier)
end

local function Armed(now)
    return stacks > 0 and now < echoEnds and seal ~= nil and seal ~= "COMMAND" and now < sealEnds
end

local function Hidden()
    if warned then return end
    warned = true
    ns.Print(L["The game hides the combat data here, so procs cannot be detected right now."])
end

-------------------------------------------------------------------------------
--  Ereignisse
-------------------------------------------------------------------------------
local E = {}

function E.UNIT_SPELLCAST_SUCCEEDED(_, _, spellID)
    if issecret(spellID) then return end
    local family = SEALS[spellID]
    if family then
        seal, sealEnds = family, GetTime() + SEAL_TIME
    elseif pending then
        pending.casts[#pending.casts + 1] = spellID -- nur fürs Protokoll
    end
end

function E.PLAYER_SWING(_, swingType)
    if issecret(swingType) then return Hidden() end
    if swingType ~= MAINHAND then return end
    local now = GetTime()
    if not seal or now >= sealEnds then return end
    if now >= echoEnds then stacks = 0 end
    if seal == "COMMAND" then
        stacks, echoEnds = min(MAX_STACKS, stacks + 1), now + ECHO_TIME
    elseif stacks > 0 and not pending then
        pending = { t = now, seal = seal, stacks = stacks, casts = {} }
        C_Timer.After(SETTLE, Resolve)
    end
end

function E.UNIT_COMBAT(_, action, _, _, school)
    local now = GetTime()
    if not (pending or Armed(now)) then return end
    if issecret(action) or issecret(school) then return Hidden() end
    if action ~= "WOUND" then return end
    local f = frames[#frames]
    if not f or f.t ~= now then
        while frames[1] and now - frames[1].t > 0.5 do table.remove(frames, 1) end
        f = { t = now, holy = 0, other = 0 }
        frames[#frames + 1] = f
    end
    if school == HOLY then f.holy = f.holy + 1 else f.other = f.other + 1 end
end

-- Tod und Waffenwechsel entfernen die Echos.
function E.PLAYER_DEAD()
    seal, stacks, pending = nil, 0, nil
end

function E.PLAYER_EQUIPMENT_CHANGED(slot)
    if slot == 16 then stacks = 0 end -- 16 = Waffenhand
end

-- Nach dem Einloggen oder /reload läuft evtl. schon ein Siegel. Außerhalb des Kampfes ist es lesbar.
local function ReadSeal()
    if seal or not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then return end
    for id, family in pairs(SEALS) do
        local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
        if ok and not issecret(aura) and type(aura) == "table" then
            local ends = aura.expirationTime
            if not issecret(ends) and type(ends) == "number" then seal, sealEnds = family, ends end
            return
        end
    end
end

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event, ...)
    local handler = E[event]
    if handler then handler(...) end
end)

-- Gelauscht wird nur, solange das Talent gelernt und das Addon eingeschaltet ist.
function ns.Refresh()
    local want = db.enabled and ns.HasTalent()
    if want == listening then return end
    listening = want
    if want then
        frame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
        frame:RegisterUnitEvent("UNIT_COMBAT", "target")
        frame:RegisterEvent("PLAYER_SWING")
        frame:RegisterEvent("PLAYER_DEAD")
        frame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
        ReadSeal()
    else
        frame:UnregisterEvent("UNIT_SPELLCAST_SUCCEEDED")
        frame:UnregisterEvent("UNIT_COMBAT")
        frame:UnregisterEvent("PLAYER_SWING")
        frame:UnregisterEvent("PLAYER_DEAD")
        frame:UnregisterEvent("PLAYER_EQUIPMENT_CHANGED")
        seal, stacks, pending = nil, 0, nil
        wipe(frames)
    end
end

function E.ADDON_LOADED(name)
    if name ~= ADDON then return end
    frame:UnregisterEvent("ADDON_LOADED")
    UnsealedWrathSoundsDB = UnsealedWrathSoundsDB or {}
    db = UnsealedWrathSoundsDB
    -- Bis 1.2.0 gab es Stufe 4 nicht. Sie bekommt den Sound aus dem Paket von Stufe 3.
    if db.sounds and not db.sounds[4] then
        db.sounds[4] = DEFAULTS.sounds[4]
        for _, pack in ipairs(ns.PACKS) do
            if pack[3] == db.sounds[3] then db.sounds[4] = pack[4] end
        end
    end
    -- Wer noch die alte Grundeinstellung hat, bekommt die neue. Eigene Auswahl bleibt.
    if db.sounds and (db.version or 1) < DB_VERSION and ns.CurrentPack(db.sounds) == "bells" then
        db.sounds = nil
    end
    db.version = DB_VERSION
    for k, v in pairs(DEFAULTS) do
        if db[k] == nil then db[k] = type(v) == "table" and CopyTable(v) or v end
    end
    db.log = db.log or {}
    ns.db = db
    if ns.BuildOptions then ns.BuildOptions() end
    frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    frame:RegisterEvent("SPELLS_CHANGED")
    frame:RegisterEvent("TRAIT_CONFIG_UPDATED")
end

E.PLAYER_ENTERING_WORLD = ns.Refresh
E.SPELLS_CHANGED = ns.Refresh
E.TRAIT_CONFIG_UPDATED = ns.Refresh

frame:RegisterEvent("ADDON_LOADED")

-------------------------------------------------------------------------------
--  Chatbefehle
-------------------------------------------------------------------------------
local function Status()
    local c = ns.counts
    ns.Print(L["Talent %s, addon %s. Releases since login: %d (0 procs: %d, 1: %d, 2: %d, 3: %d, 3 with Windfury: %d)."]:format(
        ns.HasTalent() and L["learned"] or L["not learned"], db.enabled and L["on"] or L["off"],
        c[0] + c[1] + c[2] + c[3] + c[4], c[0], c[1], c[2], c[3], c[4]))
end

function ns.Test(tier)
    if db.sounds[tier] == "none" then
        ns.Print(L["No sound is set for this tier."])
    elseif not ns.Play(tier) then
        ns.Print(L["The sound could not be played. Is sound turned on? The game only finds new sound files after a full restart."])
    end
end

SLASH_UNSEALEDWRATHSOUNDS1 = "/uws"
SlashCmdList.UNSEALEDWRATHSOUNDS = function(msg)
    local cmd, arg = strtrim(msg or ""):lower():match("^(%S*)%s*(.-)$")
    local tier = tonumber(arg)
    if cmd == "test" and tier and db.sounds[tier] then
        ns.Test(tier)
    elseif cmd == "status" then
        Status()
    elseif cmd == "debug" then
        db.debug = not db.debug or nil
        ns.Print(L["Log in chat: %s"]:format(db.debug and L["on"] or L["off"]))
    elseif cmd == "" then
        ns.OpenOptions()
    else
        ns.Print(L["/uws opens the options, /uws test 0-4 plays a sound, /uws status shows the counts, /uws debug shows every release in chat."])
    end
end
