-- Deliberately tiny simulated REFramework. This is not a game emulator.
profile = "ClaireB-Extended"
disk, hooks, warnings, frames, changes, calls = {}, {}, {}, {}, {}, {}
writes, accesses, timelineReads = 0, 0, 0
local function copy(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for key, value in pairs(t) do out[key] = copy(value) end
    return out
end
json = {
    load_file = function(path)
        if path == "RPD_Profile.json" then return {profile = profile} end
        return copy(disk[path])
    end,
    dump_file = function(path, data)
        assert(path == "RPD_Opening.json" or path == "RPD_Notes.json")
        writes = writes + 1
        if unwritable then return false end
        disk[path] = copy(data)
        return true
    end
}
reframework = {
    get_game_name = function() return "re2" end,
    is_key_down = function(_, k) assert(k == 0x76) return pressed end
}
log = {warn = function(s) warnings[#warnings+1] = s end}
re = {
    on_frame = function(fn) frames[#frames+1] = fn end,
    on_script_reset = function(fn) shutdown = fn end,
    on_draw_ui = function(fn) ui = fn end
}
output = {}
local function capture(text) output[#output+1] = text end
draw = {text = capture}
imgui = {
    tree_node = function(t) capture(t) return true end,
    tree_pop = function() end,
    text = capture,
    button = function(label) return label == button end,
    input_text = function(k, v)
        if change and k:find("##rpd2-1", 1, true) then return true, change end
        return false, v
    end,
    same_line = function() end
}
local function get(self, k) return self[k] end
local function set(self, k, v)
    assert((self == header and k == "ScenarioTypeValue")
        or (self == flow and k == "<LocalScenarioTypeSetting>k__BackingField"))
    assert(self[k] == 1 and v == 3)
    changes[#changes+1] = k
    self[k] = v
end
header = {GameStartTicks=639331312345678912, GameId=1723, ScenarioTypeValue=3, get_field=get, set_field=set}
flow = {current=3, gameHeaderSaveData=header, get_field=get, set_field=set}
function flow:call(method, v)
    if method == "get_CurrentScenarioType" then return self.current end
    assert(method == "set_CurrentScenarioType" or method == "setScenarioType")
    assert(v == 3)
    calls[#calls+1] = method
    if method == "setScenarioType" then
        local a = {[3] = 3}
        hooks.setScenarioType(a)
        assert(a[3] == 3)
    end
    if not setters_fail then self.current = v end
end

timeline = {CurrentEVIDForWwise=0, get_field=get}
function timeline:call(k, id)
    assert(id == 20051)
    if k == "checkEventPlayingNow" then return not not playing end
    if k == "checkStartEventFlag" then return not not started end
    if k == "checkEndEventFlag" then return not not ended end
    error(k)
end
sdk = {
    to_ptr = function(v) return v end,
    to_int64 = function(v) assert(type(v) == "number") return v end,
    find_type_definition = function(t)
        if t:find("TimelineEventManager") and missing == "timeline" then return end
        return {get_method=function(_, name) if name ~= missing then return name end end}
    end,
    hook = function(name, f, post)
        assert(not post and not hooks[name])
        if broken == name then error("injected") end
        hooks[name] = f
    end,
    get_managed_singleton = function(t)
        if fail_sdk then error("injected") end
        if t:find("TimelineEventManager") then
            timelineReads = timelineReads + 1
            if not no_timeline then return timeline end
        else
            accesses = accesses + 1
            return flow
        end
    end
}
function snapshot() return disk["RPD_Opening.json"] end
function emit(name) if hooks[name] then hooks[name]({}) end end
function frame(ev, count)
    timeline.CurrentEVIDForWwise = ev or 0
    for _=1,(count or 1) do for _, fn in ipairs(frames) do fn() end end
end
function choose(n)
    local args = {[3] = n}
    if hooks.setScenarioType then hooks.setScenarioType(args) end
    flow.current, header.ScenarioTypeValue = args[3], args[3]
    flow["<LocalScenarioTypeSetting>k__BackingField"] = args[3]
    return args[3]
end
function start()
    emit("setupNewGame")
    assert(choose(3) == 1)
    frame(0, 3)
end
function untouched()
    assert(#calls == 0 and #changes == 0)
end
function success()
    assert(flow.current == 3 and header.ScenarioTypeValue == 3)
    assert(#calls == 2 and #changes == 2)
    assert(snapshot().status == "done" or snapshot().status == "skip")
end
function restart()
    shutdown()
    hooks, frames, changes, calls = {}, {}, {}, {}
    _G.__rpd_extended, _G.__re2_initial_scenario_new_game_only_loaded = nil, nil
    flow.current, header.ScenarioTypeValue = 3, 3
end
