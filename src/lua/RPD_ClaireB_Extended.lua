-- RPD Replay. Install only with the RT Extended profile and its merged objectives.
-- This script owns the new-game selection and observes one introduction boundary.
if reframework:get_game_name() ~= "re2" then return end
if _G.__rpd_extended or _G.__re2_initial_scenario_new_game_only_loaded then
    log.warn("[RPD] duplicate selector")
    return
end
_G.__rpd_extended = true

local flowType = "app.ropeway.gamemastering.MainFlowManager"
local timelineType = "app.ropeway.gamemastering.TimelineEventManager"
local intro, campaign, boundary = 1, 3, 20051
local file = "RPD_Opening.json"
local function read(path)
    local ok, value = pcall(json.load_file, path)
    if ok and type(value) == "table" then return value end
    return {}
end

local profile = read("RPD_Profile.json").profile
local old = read(file)
local state = {version = 1, profile = profile, history = {}, repeats = 0}
-- Ticks exceed the safe range of JSON floating-point numbers. Never round them.
if old.version == 1 and type(old.run) == "string" and #old.run <= 30
    and old.run:match("^[1-9]%d*/[1-9]%d*$") then state.run = old.run end

local phase, status, dirty, ioError = "idle", "ready", false, false
local quiet, cleared, sample, age, poll = false, false, nil, 0, 0
local selected = false
local labels = {
    ready = "Ожидается новое второе прохождение за Клэр.",
    new = "Вступление началось. Ожидается переход к Клэр B.",
    retry = "Повтор после гибели. Проверяю прохождение.",
    load = "Загрузка без смены сценария.",
    match = "Прохождение совпало. Ожидается переход к Клэр B.",
    title = "Главное меню. Переход отменён.",
    other = "Другое прохождение. Сценарий оставлен без изменений.",
    done = "Вступление завершено. Активен сценарий Клэр B.",
    skip = "После пропуска подтверждён переход к Клэр B.",
    hooks = "Адаптер отключён. Проверьте установку перед началом игры.",
    unsafe = "Переход не подтверждён. Не сохраняйтесь в этом слоте.",
    expired = "Выбор сценария не подтверждён. Вернитесь в меню.",
    repeat_start = "Обнаружен повторный запуск вступления.",
    fault = "Ошибка адаптера. Проверьте диагностику перед сохранением."
}
local function note(code, warn)
    local history = state.history
    if #history == 16 then table.remove(history, 1) end
    history[#history + 1] = code
    if labels[code] then status = code end
    if warn then log.warn("[RPD] " .. code) end
    dirty = true
end
local function flush()
    if not dirty then return end
    state.phase, state.status = phase, status
    local ok, result = pcall(json.dump_file, file, state)
    if not ok or result == false then
        if not ioError then log.warn("[RPD] diagnostic write failed") end
        ioError = true
    end
    dirty = false
end

local function get(obj, name)
    if obj == nil then return end
    local ok, value = pcall(obj.get_field, obj, name)
    if ok then return value end
end
local function call(obj, name, ...)
    if obj == nil then return end
    local ok, value = pcall(obj.call, obj, name, ...)
    if ok then return value end
end
local function current(flow)
    local value = call(flow, "get_CurrentScenarioType")
    return tonumber(value)
end
local function identity(header)
    local ticks, id = get(header, "GameStartTicks"), get(header, "GameId")
    if math.type(ticks) == "integer" and ticks > 0 and math.type(id) == "integer"
        and id > 0 and id <= 0xffffffff then return tostring(ticks) .. "/" .. tostring(id) end
end
local function observe(value, header)
    if value ~= state.scenario or header ~= state.header then
        state.scenario, state.header = value, header
        note("scenario=" .. tostring(value) .. "/" .. tostring(header))
    end
end
local function reset(nextPhase)
    phase, quiet, cleared, sample, age, poll = nextPhase, false, false, nil, 0, 0
    dirty = true
end
local function menu()
    selected = false
    reset("idle")
    note("title")
end
local function loading()
    reset("idle")
    note("load")
end
local function resume()
    reset(state.run and "probe" or "idle")
    note("load")
end
local function death()
    if phase == "opening" or phase == "retry" or phase == "probe" then
        reset(state.run and "probe" or "idle")
        if state.run then note("retry") else note("unsafe", true) end
    else
        reset("idle")
    end
end
local function begin()
    if selected or phase == "opening" or phase == "retry" or phase == "select" then
        state.repeats = state.repeats + 1
        note("repeat_start", state.repeats == 1)
        return
    end
    reset("select")
end
local function choose(args)
    if phase ~= "select" then return end
    reset("idle")
    local requested = sdk.to_int64(args[3]) & 0xffffffff
    if requested ~= campaign then note("other") return end
    state.run = nil
    selected = true
    args[3] = sdk.to_ptr(intro)
    reset("opening")
    note("new")
end

local function sync(obj, key)
    if get(obj, key) == intro then obj:set_field(key, campaign) end
end
local function restore(flow, skipped)
    reset("idle") -- disarm before calling a method that we observe
    call(flow, "set_CurrentScenarioType", campaign)
    call(flow, "setScenarioType", campaign)
    local live = current(flow)
    local header = get(flow, "gameHeaderSaveData")
    if live == campaign then
        sync(flow, "<LocalScenarioTypeSetting>k__BackingField")
        sync(header, "ScenarioTypeValue")
    end
    local saved = get(header, "ScenarioTypeValue")
    observe(live, saved)
    if live == campaign and saved == campaign then
        note(skipped and "skip" or "done")
    else
        note("unsafe", true)
    end
end

local function watch()
    if phase == "select" then
        age = age + 1
        if age > 300 then reset("idle") note("expired", true) end
        return
    end
    if phase == "idle" then
        if poll > 0 then poll = poll - 1 return end
        poll = 119
    end
    local flow = sdk.get_managed_singleton(flowType)
    if not flow then return end
    local header = get(flow, "gameHeaderSaveData")
    local live, saved = current(flow), get(header, "ScenarioTypeValue")
    observe(live, saved)
    if phase == "idle" then return end
    age = age + 1
    local id = (phase == "probe" or not state.run) and identity(header) or nil
    local consistent = live == intro and saved == intro
    if phase == "probe" then
        -- A load may first expose the previous header. Require consecutive samples
        -- and a fresh event edge after the identity has matched.
        if consistent and id == state.run and id ~= nil and id == sample then
            reset("retry")
            selected = true
            note("match")
        else
            sample = consistent and id or nil
            if age > 600 then reset("idle") note("other") end
            return
        end
    end
    if phase == "opening" and not state.run and consistent and id then
        if id == sample then state.run, dirty = id, true end
        sample = id
    end
    local timeline = sdk.get_managed_singleton(timelineType)
    if not timeline then return end
    local playing = get(timeline, "CurrentEVIDForWwise") == boundary
        or call(timeline, "checkEventPlayingNow", boundary)
    local started = call(timeline, "checkStartEventFlag", boundary)
    local ended = call(timeline, "checkEndEventFlag", boundary)
    local active = playing or (started == true and ended == false)
    local skipped = cleared and started == true and ended == true and not active
    if not active and not skipped then
        if playing == false or (started == false and ended == false) then quiet = true end
        if started == false and ended == false then cleared = true end
        return
    end
    if not quiet then return end
    id = identity(header)
    if not consistent or (state.run and id ~= state.run) or (phase == "retry" and not id) then
        reset("idle")
        if live == campaign and saved == campaign then note("done") else note("unsafe", true) end
        return
    end
    restore(flow, skipped)
end

local failed = false
local function guard(fn)
    return function(...)
        if failed then return end
        local ok = pcall(fn, ...)
        if not ok then
            failed = true
            reset("idle")
            note("fault", true)
        end
    end
end
local def = sdk.find_type_definition(flowType)
local function hook(name, fn)
    local method = def and def:get_method(name)
    if not method then return false end
    local ok, result = pcall(sdk.hook, method, guard(fn), nil)
    return ok and result ~= false
end
local function install()
    if profile ~= "ClaireB-Extended" and profile ~= "ClaireB-Extended-NoHD" then return false end
    if not def or not sdk.to_int64 or not sdk.to_ptr or not def:get_method("get_CurrentScenarioType")
        or not def:get_method("set_CurrentScenarioType") or not sdk.find_type_definition(timelineType) then return false end
    if not hook("goLoadGameData", loading) or not hook("setupLoadGameData", resume)
        or not hook("goTitle", menu) or not hook("goResetGameToTitle", menu)
        or not hook("goResetGameToStoryContinue", resume)
        or not hook("goGameOver", death) or not hook("setScenarioType", choose) then return false end
    for _, name in ipairs({"goResult", "goResultExtra"}) do hook(name, menu) end
    for _, name in ipairs({"goGameOverSimple", "goGameOverWhite"}) do hook(name, death) end
    return hook("setupNewGame", begin)
end
local ok, installed = pcall(install)
if ok and installed then
    _G.__re2_initial_scenario_new_game_only_loaded = true
    note("ready")
else
    failed = true
    note("hooks", true)
end
local tick = guard(watch)
re.on_frame(function() tick() flush() end)
re.on_script_reset(flush)
re.on_draw_ui(function()
    if not imgui.tree_node("RPD | Клэр B — вступление") then return end
    imgui.text(labels[status])
    imgui.text("ScenarioType = " .. tostring(state.scenario) .. "    |    Заголовок = " .. tostring(state.header))
    if ioError then imgui.text("Не удалось записать диагностику. Повтор после перезапуска не гарантирован.") end
    imgui.tree_pop()
end)
flush()
