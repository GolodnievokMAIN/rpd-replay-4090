-- RPD Notes. Keep the four campaign keys and the six original JSON keys stable.
if reframework:get_game_name() ~= "re2" then return end
local file = "RPD_Notes.json"
local routes = {
    {"Leon A", "Леон A"}, {"Claire B", "Клэр B"},
    {"Claire A", "Клэр A"}, {"Leon B", "Леон B"}
}
local fields = {
    {"Next stop", "Куда идти"}, {"Locked door", "Запертая дверь"},
    {"Clue", "Подсказка"}, {"Code", "Код"},
    {"Stash", "Тайник"}, {"Save slot", "Слот сохранения"}
}
local ok, notes = pcall(json.load_file, file)
local broken = not ok or (notes ~= nil and type(notes) ~= "table")
if type(notes) ~= "table" then notes = {} end
local page = tonumber(notes.page) or 1
if not routes[page] then page = 1 end
for _, route in ipairs(routes) do
    local key = route[1]
    if notes[key] == nil then notes[key] = {} end
    if type(notes[key]) ~= "table" then broken = true end
end
local message = ""
local function store()
    if broken then return end
    notes.page = page
    local written, result = pcall(json.dump_file, file, notes)
    message = written and result == true and "Сохранено" or "Ошибка записи"
end
local function value(entry, key)
    if type(entry[key]) == "string" then return entry[key] end
    return ""
end

re.on_draw_ui(function()
    if not imgui.tree_node("RPD | Заметки") then return end
    if broken then
        imgui.text("Не удалось прочитать заметки. Проверьте RPD_Notes.json.")
        imgui.tree_pop()
        return
    end
    for i, route in ipairs(routes) do
        if i > 1 then imgui.same_line() end
        if imgui.button(route[2]) then page = i store() end
    end
    imgui.text(routes[page][2] .. "    |    Для просмотра удерживайте F7")
    local entry = notes[routes[page][1]]
    for i, field in ipairs(fields) do
        local key, label = field[1], field[2]
        local changed, text = imgui.input_text(label .. "##rpd" .. page .. "-" .. i, value(entry, key))
        if changed then
            entry[key] = text
            message = "Есть несохранённые изменения"
        end
    end
    if imgui.button("Сохранить заметки") then store() end
    imgui.same_line()
    imgui.text(message)
    imgui.tree_pop()
end)

re.on_frame(function()
    if broken or not reframework:is_key_down(0x76) then return end
    local y = 130
    local function print_line(text)
        draw.text(text, 81, y + 1, 0xFF000000)
        draw.text(text, 80, y, 0xFFFFFFFF)
        y = y + 24
    end
    print_line("RPD    /    " .. routes[page][2])
    local entry = notes[routes[page][1]]
    for _, field in ipairs(fields) do
        local text = value(entry, field[1])
        if text ~= "" then print_line(field[2] .. " — " .. text) end
    end
end)
