-- Profession window probe (PLAN_profwindow.md, 13 Dec): what we need before putting our own side tab,
-- a count badge and request counts on Blizzard's profession window, jumping to a recipe, and a tabard
-- icon on guildies' lines in public channels. Dev only: the CurseForge build leaves all of this out.
--
-- /ynm dev profprobe            With a profession window open: which window it is (ProfessionsFrame or
--                               TradeSkillFrame), its named parts and children with where they sit, the
--                               recipe list (can its rows be found, which recipe each row is), what's
--                               selected, and which functions exist. Reads only.
-- /ynm dev profprobe hover      For 20 s, notes every frame under the mouse (its debug name, size and
--                               where it sits against the window): point at the side tabs.
-- /ynm dev profprobe jump       Selects another recipe I know in the open window (C_TradeSkillUI.OpenRecipe
--                               first, then the recipe list's SelectRecipe), says whether it worked, and
--                               watches for blocked-action errors for 3 minutes (craft something after).
-- /ynm dev profprobe chat on|off   Notes public channel lines: are sender and text readable or secret,
--                               is the sender a guildie. Our own event frame, nothing of theirs touched.
-- /ynm dev profprobe icon on|off   Adds a chat filter that puts a test owl before guildies' public
--                               channel lines (the text only, never the name).
--
-- Answers go to YeahNahMateDB.ideaprobe.profwin (saved at /reload). No one's name or text is kept:
-- only counts, frame names and recipe numbers.
local ADDON, ns = ...

--@do-not-package@
local function Secret(v) return issecretvalue and issecretvalue(v) or false end
local function Store()
    YeahNahMateDB.ideaprobe = YeahNahMateDB.ideaprobe or {}
    local s = YeahNahMateDB.ideaprobe
    s.profwin = s.profwin or {}
    return s.profwin
end

local PP = {}
ns.ProfProbe = PP

local function Call(obj, method, ...)
    local fn = type(obj) == "table" and obj[method]
    if type(fn) ~= "function" then return nil, "no " .. method end
    local ok, a, b, c, d = pcall(fn, obj, ...)
    if not ok then return nil, "error: " .. tostring(a) end
    return a, b, c, d
end
local function Num(f, method)
    local v = Call(f, method)
    if type(v) ~= "number" or Secret(v) then return nil end
    return v
end
local function DebugName(f)
    local n = Call(f, "GetDebugName")
    if type(n) == "string" and not Secret(n) and n ~= "" then return n end
    n = Call(f, "GetName")
    return (type(n) == "string" and not Secret(n)) and n or "(no name)"
end
local function Loaded(name)
    if not (C_AddOns and C_AddOns.IsAddOnLoaded) then return "?" end
    local ok, v = pcall(C_AddOns.IsAddOnLoaded, name)
    return ok and (v and "loaded" or "not loaded") or "?"
end

-- The window that's showing (or the first that exists).
local WINDOWS = { "ProfessionsFrame", "TradeSkillFrame", "CraftFrame" }
local function Window()
    local first, firstName
    for _, name in ipairs(WINDOWS) do
        local f = _G[name]
        if type(f) == "table" then
            if Call(f, "IsShown") then return f, name end
            first, firstName = first or f, firstName or name
        end
    end
    return first, firstName
end

-- Where a frame sits against the window: "x,y wxh" from the window's top left, "right of it" etc.
local function Place(f, win)
    local l, t, w, h = Num(f, "GetLeft"), Num(f, "GetTop"), Num(f, "GetWidth"), Num(f, "GetHeight")
    if not (l and t and w and h) then return "not placed" end
    local s = string.format("%dx%d", w, h)
    local wl, wt, wr = Num(win, "GetLeft"), Num(win, "GetTop"), Num(win, "GetRight")
    if wl and wt and wr then
        s = s .. string.format(" at %d,%d", l - wl, wt - t)
        if l >= wr - 2 then s = s .. " (outside, right)" elseif l + w <= wl + 2 then s = s .. " (outside, left)" end
    end
    return s
end

local function Frameish(v) return type(v) == "table" and type(v.GetObjectType) == "function" end

-- The window's named parts (its keys), one level down for the pages.
local function Keys(f, depth, out, prefix, seen)
    seen = seen or {}
    if seen[f] or depth < 0 then return end
    seen[f] = true
    local names = {}
    for k, v in pairs(f) do
        if type(k) == "string" and Frameish(v) and not seen[v] then names[#names + 1] = k end
    end
    table.sort(names)
    for _, k in ipairs(names) do
        local v = f[k]
        local shown = Call(v, "IsShown")
        out[#out + 1] = prefix .. k .. " (" .. tostring(Call(v, "GetObjectType")) .. (shown and ", shown" or "") .. ")"
        if depth > 0 and #out < 250 then Keys(v, depth - 1, out, prefix .. k .. ".", seen) end
    end
end

-- The recipe list: retail's CraftingPage.RecipeList.ScrollBox. Rows are frames whose element data is a
-- tree node: node:GetData() = { recipeInfo = ... } or { categoryInfo = ... }.
local function RecipeList(win)
    local cp = type(win) == "table" and win.CraftingPage
    local rl = cp and cp.RecipeList
    return rl, rl and rl.ScrollBox, cp
end

local function RowInfo(row)
    local node = Call(row, "GetElementData")
    local data = node and Call(node, "GetData")
    if type(data) ~= "table" then return { kind = "no data" } end
    local r = { kind = data.recipeInfo and "recipe" or data.categoryInfo and "category" or "other" }
    if data.recipeInfo then r.id = data.recipeInfo.recipeID end
    local kids = {}
    for k, v in pairs(row) do
        if type(k) == "string" and Frameish(v) then kids[#kids + 1] = k end
    end
    table.sort(kids)
    r.parts = table.concat(kids, ",")
    r.size = string.format("%sx%s", tostring(Num(row, "GetWidth")), tostring(Num(row, "GetHeight")))
    return r
end

-- The selected recipe, read every way we know (only Get* calls).
local function Selected(win)
    local rl, _, cp = RecipeList(win)
    local out = {}
    local sf = cp and cp.SchematicForm
    local ri = sf and Call(sf, "GetRecipeInfo")
    out.schematic = type(ri) == "table" and ri.recipeID or nil
    local sel = rl and rl.selectionBehavior
    local node = sel and Call(sel, "GetFirstSelectedElementData")
    local data = node and Call(node, "GetData")
    out.list = type(data) == "table" and data.recipeInfo and data.recipeInfo.recipeID or nil
    return out
end

local function Snapshot()
    local api = C_TradeSkillUI or {}
    local out = { at = date("%H:%M:%S"), version = ns.VERSION, windows = {}, fn = {}, addons = {} }
    for _, name in ipairs(WINDOWS) do
        local f = _G[name]
        out.windows[name] = type(f) == "table" and (Call(f, "IsShown") and "shown" or "hidden") or "missing"
    end
    for _, a in ipairs({ "Blizzard_Professions", "Blizzard_TradeSkillUI", "Blizzard_ProfessionsTemplates", "Blizzard_CraftUI" }) do
        out.addons[a] = Loaded(a)
    end
    for _, k in ipairs({ "OpenRecipe", "GetAllRecipeIDs", "GetRecipeInfo", "GetBaseProfessionInfo", "GetChildProfessionInfo",
        "IsTradeSkillReady", "IsTradeSkillLinked", "IsTradeSkillGuild", "GetRecipeSchematic", "CraftRecipe", "GetCraftableCount",
        "SetRecipeItemNameFilter", "GetRecipesTracked", "SetRecipeTracked" }) do
        out.fn["C_TradeSkillUI." .. k] = type(api[k]) == "function" and "yes" or "no"
    end
    out.fn.ChatFrame_AddMessageEventFilter = type(ChatFrame_AddMessageEventFilter) == "function" and "yes" or "no"
    out.fn.IsGuildMember = type(IsGuildMember) == "function" and "yes" or "no"
    out.fn.GetMouseFoci = type(GetMouseFoci) == "function" and "yes" or "no"

    local win, name = Window()
    out.window = name or "none"
    if win then
        out.shown = Call(win, "IsShown") and true or false
        out.size = Place(win, win)
        out.protected = tostring(Call(win, "IsProtected"))
        out.forbidden = tostring(Call(win, "IsForbidden"))
        out.keys = {}
        Keys(win, 1, out.keys, "")
        -- Every child, shown or not, with where it sits (side tabs show up as "outside, right/left").
        out.children = {}
        local ok, kids = pcall(function() return { win:GetChildren() } end)
        for _, k in ipairs(ok and kids or {}) do
            out.children[#out.children + 1] = DebugName(k) .. " [" .. tostring(Call(k, "GetObjectType")) .. "] "
                .. (Call(k, "IsShown") and "shown " or "hidden ") .. Place(k, win)
        end
        -- The profession on show.
        local base = api.GetBaseProfessionInfo and select(2, pcall(api.GetBaseProfessionInfo))
        if type(base) == "table" then out.profession = tostring(base.professionName) .. " (" .. tostring(base.professionID) .. ")" end
        out.ready = api.IsTradeSkillReady and tostring(select(2, pcall(api.IsTradeSkillReady))) or "?"
        out.linked = api.IsTradeSkillLinked and tostring(select(2, pcall(api.IsTradeSkillLinked))) or "?"
        -- Recipe list rows.
        local rl, box = RecipeList(win)
        out.list = { found = rl and "yes" or "no", scrollbox = box and "yes" or "no" }
        if rl then
            out.list.SelectRecipe = type(rl.SelectRecipe) == "function" and "yes" or "no"
            out.list.selectionBehavior = rl.selectionBehavior and "yes" or "no"
        end
        if box then
            out.list.ForEachFrame = type(box.ForEachFrame) == "function" and "yes" or "no"
            out.list.RegisterCallback = type(box.RegisterCallback) == "function" and "yes" or "no"
            local evs = {}
            for k in pairs(type(box.Event) == "table" and box.Event or {}) do evs[#evs + 1] = k end
            table.sort(evs)
            out.list.events = table.concat(evs, ",")
            local rows, recipes, cats = {}, 0, 0
            pcall(box.ForEachFrame, box, function(row)
                local r = RowInfo(row)
                if r.kind == "recipe" then recipes = recipes + 1 elseif r.kind == "category" then cats = cats + 1 end
                if #rows < 4 then rows[#rows + 1] = r end
            end)
            out.list.recipes, out.list.categories, out.list.sample = recipes, cats, rows
        end
        out.selected = Selected(win)
    end
    Store().snap = out
    PP.snap = out
    local function Kids()
        local n, outside = 0, 0
        for _, c in ipairs(out.children or {}) do n = n + 1; if c:find("outside", 1, true) then outside = outside + 1 end end
        return n, outside
    end
    local n, outside = Kids()
    out.summary = string.format("%s (%s), %s; %d children, %d outside its edge; recipe list %s, %s recipe rows, %s headers; selected %s; OpenRecipe %s; chat filter %s",
        out.window, out.shown and "shown" or "not shown", tostring(out.profession or "no profession"), n, outside,
        out.list and out.list.found or "no", tostring(out.list and out.list.recipes or 0), tostring(out.list and out.list.categories or 0),
        tostring(out.selected and (out.selected.schematic or out.selected.list) or "none"), out.fn["C_TradeSkillUI.OpenRecipe"],
        out.fn.ChatFrame_AddMessageEventFilter)
    ns.Print("Profession window probe: " .. out.summary .. ". /reload saves.")
    return out
end

---------------------------------------------------------------------------------------------------
-- Hover: what's under the mouse, for 20 s.

local hoverTicker
local function Hover()
    if hoverTicker then hoverTicker:Cancel() end
    local s = Store()
    s.hover = { at = date("%H:%M:%S"), seen = {} }
    local seen, n = {}, 0
    hoverTicker = C_Timer.NewTicker(0.25, function()
        n = n + 1
        local f
        if GetMouseFoci then
            local ok, list = pcall(GetMouseFoci)
            f = ok and type(list) == "table" and list[1] or nil
        elseif GetMouseFocus then
            local ok, v = pcall(GetMouseFocus)
            f = ok and v or nil
        end
        if f and not seen[f] then
            seen[f] = true
            local win = Window()
            local parent = Call(f, "GetParent")
            local line = DebugName(f) .. " [" .. tostring(Call(f, "GetObjectType")) .. "] " .. (win and Place(f, win) or "")
                .. " parent " .. (parent and DebugName(parent) or "none")
            table.insert(s.hover.seen, line)
            print("|cff33ff99YNM hover|r " .. line)
        end
        if n >= 80 then
            hoverTicker:Cancel(); hoverTicker = nil
            ns.Print("Hover watch done: " .. #s.hover.seen .. " frames noted. /reload saves.")
        end
    end)
    ns.Print("Hover watch on for 20 s: point at each side tab of the profession window, and at a recipe row.")
end

---------------------------------------------------------------------------------------------------
-- Jump to a recipe, then watch for blocked actions.

local blockFrame = CreateFrame("Frame")
local blockUntil = 0
for _, ev in ipairs({ "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN" }) do pcall(blockFrame.RegisterEvent, blockFrame, ev) end
blockFrame:SetScript("OnEvent", function(_, ev, who, what)
    if GetTime() > blockUntil then return end
    local j = Store().jump
    if not j then return end
    j.blocked = j.blocked or {}
    local line = ev .. ": " .. tostring(who) .. " " .. tostring(what)
    table.insert(j.blocked, line)
    ns.Print("|cffff5555" .. line .. "|r")
end)

local function Jump()
    local api = C_TradeSkillUI or {}
    local win = Window()
    local s = Store()
    local j = { at = date("%H:%M:%S") }
    s.jump = j
    if not (win and Call(win, "IsShown")) then
        j.result = "no profession window open"
        ns.Print("Jump: open one of your profession windows first.")
        return
    end
    local before = Selected(win)
    local cur = before.schematic or before.list
    -- The last learned recipe that isn't the selected one (likely further down the list).
    local target
    local ok, ids = pcall(api.GetAllRecipeIDs or function() return {} end)
    for _, id in ipairs(ok and type(ids) == "table" and ids or {}) do
        local ok2, info = pcall(api.GetRecipeInfo, id)
        if ok2 and type(info) == "table" and info.learned and id ~= cur then target = id end
    end
    if not target then
        j.result = "no other learned recipe found"
        ns.Print("Jump: no other recipe you know found in this window.")
        return
    end
    j.from, j.to = cur, target
    local function Check(how)
        local after = Selected(win)
        j[how] = string.format("schematic %s, list %s", tostring(after.schematic), tostring(after.list))
        return after.schematic == target or after.list == target
    end
    blockUntil = GetTime() + 180
    if type(api.OpenRecipe) == "function" then
        local ok3, err = pcall(api.OpenRecipe, target)
        j.openRecipe = ok3 and "called" or ("error: " .. tostring(err))
    else
        j.openRecipe = "no function"
    end
    C_Timer.After(0.5, function()
        if Check("afterOpenRecipe") then
            j.result = "OpenRecipe worked"
        else
            local rl = RecipeList(win)
            local info = api.GetRecipeInfo and select(2, pcall(api.GetRecipeInfo, target))
            if rl and type(rl.SelectRecipe) == "function" and type(info) == "table" then
                local ok4, err = pcall(rl.SelectRecipe, rl, info, true)
                j.selectRecipe = ok4 and "called" or ("error: " .. tostring(err))
            else
                j.selectRecipe = "not possible"
            end
            j.result = Check("afterSelectRecipe") and "SelectRecipe worked (OpenRecipe didn't)" or "neither worked"
        end
        local name = api.GetRecipeInfo and select(2, pcall(api.GetRecipeInfo, target))
        ns.Print("Jump to " .. tostring(type(name) == "table" and name.name or target) .. ": " .. j.result
            .. ". Now craft one thing from this window: any red 'blocked' line in the next 3 minutes is noted. /reload saves.")
    end)
end

---------------------------------------------------------------------------------------------------
-- Public channel lines: readable? guildie? And the test owl through a chat filter.

local chatFrame = CreateFrame("Frame")
local function ChatWatching() return Store().chatWatch end
local function IsGuildie(sender, guid)
    if type(sender) ~= "string" or Secret(sender) then return nil end
    local key = ns.Key(sender)
    if key and ns.Guild and ns.Guild.IsMember and ns.Guild.IsMember(key) then return true end
    if type(guid) == "string" and not Secret(guid) and IsGuildMember then
        local ok, v = pcall(IsGuildMember, guid)
        if ok and v == true then return true end
    end
    return false
end
local function Bump(t, k) t[k] = (t[k] or 0) + 1 end
chatFrame:SetScript("OnEvent", function(_, ev, text, sender, _, _, _, _, _, _, _, _, _, guid)
    if not ChatWatching() then return end
    ns.Safe(function()
        local c = Store().chat
        Bump(c, "lines")
        Bump(c, Secret(text) and "textSecret" or "textReadable")
        Bump(c, Secret(sender) and "senderSecret" or "senderReadable")
        Bump(c, Secret(guid) and "guidSecret" or (type(guid) == "string" and "guidReadable" or "guidMissing"))
        local g = IsGuildie(sender, guid)
        Bump(c, g == true and "guildie" or g == false and "notGuildie" or "guildieUnknown")
        Bump(c, "where:" .. (InCombatLockdown and InCombatLockdown() and "fight" or (IsInInstance and select(1, IsInInstance()) and "instance" or "world")))
    end)
end)
local function ChatWatch(on)
    local s = Store()
    s.chatWatch = on or nil
    if on then
        s.chat = s.chat or {}
        pcall(chatFrame.RegisterEvent, chatFrame, "CHAT_MSG_CHANNEL")
    else
        pcall(chatFrame.UnregisterEvent, chatFrame, "CHAT_MSG_CHANNEL")
    end
end

local filterAdded = false
local function IconFilter(_, _, text, sender, ...)
    if not Store().icon then return false end
    if type(text) ~= "string" or Secret(text) then return false end
    local guid = select(10, ...)
    if not IsGuildie(sender, guid) then return false end
    local c = Store().chat or {}
    Store().chat = c
    Bump(c, "owlsAdded")
    return false, "|T" .. ns.UI.MINI .. ":0|t " .. text, sender, ...
end
local function Icon(on)
    local s = Store()
    s.icon = on or nil
    if on and not filterAdded then
        local add = ChatFrame_AddMessageEventFilter
        if type(add) ~= "function" then
            s.iconResult = "no filter function"
            ns.Print("Test owl: this client has no chat filter function.")
            return
        end
        local ok, err = pcall(add, "CHAT_MSG_CHANNEL", IconFilter)
        s.iconResult = ok and "filter added" or ("error: " .. tostring(err))
        filterAdded = ok
    end
    -- The filter stays registered until /reload; with icon off it passes every line through untouched.
end

function PP.ChatSummary()
    local c = Store().chat
    if not c or not c.lines then return "no public channel lines seen yet" end
    return string.format("%d lines: text readable %d / secret %d, sender readable %d / secret %d, guildies %d, owls added %d",
        c.lines, c.textReadable or 0, c.textSecret or 0, c.senderReadable or 0, c.senderSecret or 0, c.guildie or 0, c.owlsAdded or 0)
end
function PP.Store() return Store() end

-- The overview page (13 Dec): every frame and text under the page that's showing (not the crafting
-- page), with sizes, places, the text of each label and any profession fields, so lines can be added
-- under its profession bars. /ynm dev profprobe book, with the overview tab open.
local ID_KEYS = { "professionID", "skillLineID", "tradeSkillID", "skillLine", "professionInfo", "info", "data" }
local function BookWalk(f, win, depth, out, prefix)
    if #out >= 400 or depth < 0 then return end
    local kind = tostring(Call(f, "GetObjectType"))
    local line = prefix .. DebugName(f):gsub("^ProfessionsFrame%.", "") .. " [" .. kind .. "] "
        .. (Call(f, "IsShown") and "shown " or "hidden ") .. Place(f, win)
    if kind == "FontString" then
        local t = Call(f, "GetText")
        if type(t) == "string" and not Secret(t) then line = line .. ' "' .. t:sub(1, 60) .. '"' end
    elseif kind == "Texture" then
        local a = Call(f, "GetAtlas")
        local tx = Call(f, "GetTexture")
        if type(a) == "string" and not Secret(a) then line = line .. " atlas " .. a
        elseif tx ~= nil and not Secret(tx) then line = line .. " tex " .. tostring(tx) end
    end
    for _, k in ipairs(ID_KEYS) do
        local v = rawget(f, k)
        if type(v) == "number" or type(v) == "string" then line = line .. " " .. k .. "=" .. tostring(v)
        elseif type(v) == "table" and not Frameish(v) then
            local bits = {}
            for kk, vv in pairs(v) do
                if (type(vv) == "number" or type(vv) == "string") and not Secret(vv) and #bits < 8 then
                    bits[#bits + 1] = tostring(kk) .. "=" .. tostring(vv):sub(1, 30)
                end
            end
            table.sort(bits)
            line = line .. " " .. k .. "{" .. table.concat(bits, ",") .. "}"
        end
    end
    out[#out + 1] = line
    if kind == "FontString" or kind == "Texture" or kind == "MaskTexture" then return end
    local regions = { Call(f, "GetRegions") }
    for _, r in ipairs(regions) do if Frameish(r) then BookWalk(r, win, 0, out, prefix .. "  ") end end
    local kids = { Call(f, "GetChildren") }
    for _, c in ipairs(kids) do if Frameish(c) then BookWalk(c, win, depth - 1, out, prefix .. "  ") end end
end
local function Book()
    local win = Window()
    if not (win and Call(win, "IsShown")) then ns.Print("Open your profession window on the overview tab first."); return end
    local out, pages = {}, {}
    for k, v in pairs(win) do
        if type(k) == "string" and Frameish(v) and Call(v, "IsShown") and k ~= "CraftingPage" and k ~= "NineSlice"
            and k:find("Page") then pages[#pages + 1] = k end
    end
    table.sort(pages)
    for _, k in ipairs(pages) do BookWalk(win[k], win, 7, out, "") end
    Store().book = { at = date("%H:%M:%S"), pages = table.concat(pages, ", "), lines = out }
    ns.Print(string.format("Overview page check saved: %d parts on %s.", #out, #pages > 0 and table.concat(pages, ", ") or "no page (is the overview tab open?)"))
end
function PP.BookSummary()
    local b = Store().book
    if not b then return "not run yet" end
    return string.format("%s: %d parts on %s", b.at, #b.lines, b.pages ~= "" and b.pages or "no page")
end

ns.devCommands.profprobe = function(arg)
    arg = arg or ""
    if arg == "book" then ns.Safe(Book)
    elseif arg == "hover" then ns.Safe(Hover)
    elseif arg == "jump" then ns.Safe(Jump)
    elseif arg == "chat on" or arg == "chat off" then
        ChatWatch(arg == "chat on")
        ns.Print("Public chat watch " .. (arg == "chat on" and "on: say something in General or Trade, or wait for guildies to." or "off. " .. PP.ChatSummary()))
    elseif arg == "icon on" or arg == "icon off" then
        Icon(arg == "icon on")
        ns.Print("Test owl " .. (arg == "icon on" and ("on (" .. tostring(Store().iconResult) .. "): guildies' lines in public channels get an owl in front.") or "off."))
    else
        ns.Safe(Snapshot)
    end
end
ns.Listen("LOGIN", function()
    local s = YeahNahMateDB and YeahNahMateDB.ideaprobe and YeahNahMateDB.ideaprobe.profwin
    if s and s.chatWatch then ChatWatch(true) end
    if s and s.icon then Icon(true) end
end)
--@end-do-not-package@
