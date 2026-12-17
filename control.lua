local MOD = "lnp"
local REFRESH_INTERVAL = 60
local SURFACE_SCAN_BATCH_SIZE = 5
local MIN_SLOTS_PER_SURFACE = 7
local SLOTS_PER_ROW = 7
local MAX_ROWS_PER_SURFACE = 3
local MAX_SLOTS_PER_SURFACE = SLOTS_PER_ROW * MAX_ROWS_PER_SURFACE
local item_qualities

local function normalized_slot_count(slot_count)
  slot_count = slot_count or MIN_SLOTS_PER_SURFACE
  slot_count = math.max(MIN_SLOTS_PER_SURFACE, math.min(MAX_SLOTS_PER_SURFACE, slot_count))
  return math.ceil(slot_count / SLOTS_PER_ROW) * SLOTS_PER_ROW
end

local function player_data(player)
  storage.lnp = storage.lnp or {}
  storage.lnp[player.index] = storage.lnp[player.index] or {}
  local data = storage.lnp[player.index]
  data.visible = data.visible or false
  data.surfaces = data.surfaces or {}
  data.slots = data.slots or {}
  data.slot_counts = data.slot_counts or {}
  return data
end

local function surface_networks(surface, force)
  local networks = {}
  local seen = {}
  local roboports = surface.find_entities_filtered({
    force = force,
    type = "roboport",
  })

  for _, entity in pairs(roboports) do
    local network = entity.logistic_network
    if network and not seen[network.network_id] then
      seen[network.network_id] = true
      networks[#networks + 1] = network
    end
  end

  return networks, #roboports
end

local function get_item_qualities()
  if not item_qualities then
    item_qualities = {}
    for quality_name in pairs(prototypes.quality) do
      item_qualities[#item_qualities + 1] = quality_name
    end
  end
  return item_qualities
end

local function item_counts(networks, slots)
  local counts = {}
  local selected = {}
  for _, item_name in pairs(slots) do
    if item_name then
      selected[item_name] = true
      counts[item_name] = 0
    end
  end

  if not next(selected) then
    return counts
  end

  local qualities = get_item_qualities()
  for _, network in ipairs(networks) do
    for item_name in pairs(selected) do
      for _, quality_name in ipairs(qualities) do
        counts[item_name] = counts[item_name] + network.get_item_count({
          name = item_name,
          quality = quality_name,
        })
      end
    end
  end
  return counts
end

local function find_surface(surface_index)
  local surface = game.surfaces[surface_index]
  if surface and surface.valid then
    return surface
  end
end

local function refresh_surface_row(player, surface, row)
  local data = player_data(player)
  local networks, roboport_count = surface_networks(surface, player.force)
  local slots = data.slots[surface.index] or {}
  local slot_count = data.slot_counts[surface.index] or MIN_SLOTS_PER_SURFACE
  local counts = item_counts(networks, slots)

  local header = row["lnp-surface-header"]
  header.style.horizontal_align = "left"
  header.style.vertical_align = "center"
  header.style.horizontally_stretchable = true
  local surface_name_button = header["lnp-surface-name"]
    or header["lnp-surface-name-" .. surface.index]
  surface_name_button.caption = {
    "lnp.surface-caption",
    surface.name,
    roboport_count,
  }
  surface_name_button.style.horizontally_stretchable = true
  surface_name_button.style.font = "default-bold"
  surface_name_button.style.font_color = {0.85, 0.85, 0.85}
  surface_name_button.style.hovered_font_color = {0.85, 0.85, 0.85}
  surface_name_button.style.clicked_font_color = {0.85, 0.85, 0.85}
  surface_name_button.style.disabled_font_color = {0.85, 0.85, 0.85}
  surface_name_button.style.horizontal_align = "left"
  local grid = row["lnp-items"]["lnp-item-grid"]
  for slot_index = 1, slot_count do
    local slot = grid["lnp-slot-flow-" .. slot_index]
    local button = slot["lnp-slot-" .. slot_index]
    local count_label = slot["lnp-count-" .. slot_index]
    local item_name = slots[slot_index]
    count_label.ignored_by_interaction = true
    if button.elem_value ~= item_name then
      button.elem_value = item_name
    end

    if item_name then
      local count = counts[item_name] or 0
      count_label.caption = tostring(count)
      button.tooltip = {"lnp.item-tooltip", prototypes.item[item_name].localised_name, count}
    else
      count_label.caption = ""
      button.tooltip = {"lnp.empty-slot-tooltip"}
    end
  end
end

local function refresh_surface_rows(player, frame)
  local data = player_data(player)
  local list = frame["lnp-content"]["lnp-scroll"]["lnp-surface-list"]
  local surface_count = #data.surfaces
  if surface_count == 0 then
    return
  end

  data.refresh_cursor = (data.refresh_cursor or 0) % surface_count + 1
  local surface_index = data.surfaces[data.refresh_cursor]
  local surface = find_surface(surface_index)
  local row = list["lnp-row-" .. surface_index]
  if surface and row then
    refresh_surface_row(player, surface, row)
  end
end

local function set_surface_dropdown(player, frame, options)
  local data = player_data(player)
  local valid_options = {}
  local items = {{"lnp.add-surface"}}
  for _, surface_index in ipairs(options) do
    local surface = find_surface(surface_index)
    if surface then
      valid_options[#valid_options + 1] = surface_index
      items[#items + 1] = surface.name
    end
  end

  local dropdown = frame["lnp-content"]["lnp-add-surface"]
  dropdown.items = items
  dropdown.selected_index = 1
  dropdown.enabled = #valid_options > 0
  data.add_surface_options = valid_options
end

local function refresh_surface_dropdown(player, frame)
  local data = player_data(player)
  local added = {}
  for _, surface_index in ipairs(data.surfaces) do
    added[surface_index] = true
  end

  local cached_options = {}
  for _, surface_index in ipairs(data.add_surface_options or {}) do
    if not added[surface_index] and find_surface(surface_index) then
      cached_options[#cached_options + 1] = surface_index
    end
  end
  set_surface_dropdown(player, frame, cached_options)

  local surface_indices = {}
  for _, surface in pairs(game.surfaces) do
    if surface.valid then
      surface_indices[#surface_indices + 1] = surface.index
    end
  end
  data.surface_dropdown_scan = {
    added = added,
    cursor = 1,
    options = {},
    surface_indices = surface_indices,
  }
end

local function process_surface_dropdown_scans()
  for _, player in pairs(game.players) do
    local data = storage.lnp and storage.lnp[player.index]
    local scan = data and data.surface_dropdown_scan
    if scan then
      local frame = player.gui.screen[MOD .. "-frame"]
      if not frame or not frame.valid then
        data.surface_dropdown_scan = nil
      else
        local processed = 0
        while scan.cursor <= #scan.surface_indices
          and processed < SURFACE_SCAN_BATCH_SIZE
        do
          local surface_index = scan.surface_indices[scan.cursor]
          scan.cursor = scan.cursor + 1
          processed = processed + 1
          if not scan.added[surface_index] then
            local surface = find_surface(surface_index)
            if surface and surface.count_entities_filtered({
              force = player.force,
              type = "roboport",
            }) > 0 then
              scan.options[#scan.options + 1] = surface_index
            end
          end
        end

        if scan.cursor > #scan.surface_indices then
          table.sort(scan.options, function(a, b)
            return game.surfaces[a].name < game.surfaces[b].name
          end)
          data.surface_dropdown_scan = nil
          set_surface_dropdown(player, frame, scan.options)
        end
      end
    end
  end
end

local function add_surface_row(player, list, surface_index, index)
  local data = player_data(player)
  local surface = find_surface(surface_index)
  if not surface then
    return
  end

  data.slots[surface_index] = data.slots[surface_index] or {}
  local slot_count = normalized_slot_count(data.slot_counts[surface_index])
  data.slot_counts[surface_index] = slot_count
  local row = list.add({
    type = "flow",
    name = "lnp-row-" .. surface_index,
    index = index,
    direction = "vertical",
  })
  row.style.vertical_spacing = 2
  local header = row.add({
    type = "flow",
    name = "lnp-surface-header",
    direction = "horizontal",
  })
  header.style.horizontal_spacing = 6
  header.style.horizontal_align = "left"
  header.style.vertical_align = "center"
  header.style.horizontally_stretchable = true
  local reorder_button = header.add({
    type = "button",
    name = "lnp-reorder-surface-" .. surface_index,
    caption = data.reorder_surface == surface_index and "●" or "|||",
    style = "frame_action_button",
    tooltip = {"lnp.reorder-surface-tooltip"},
    tags = {lnp_action = "reorder-surface", lnp_surface = surface_index},
  })
  reorder_button.style.width = 20
  reorder_button.style.height = 18
  reorder_button.style.font = "default-small-bold"
  reorder_button.mouse_button_filter = {"left"}
  local surface_name_button = header.add({
    type = "button",
    name = "lnp-surface-name",
    caption = surface.name,
    style = "transparent_button",
    tooltip = {"lnp.copy-paste-surface-tooltip"},
    tags = {
      lnp_action = "copy-paste-surface",
      lnp_surface = surface_index,
    },
  })
  surface_name_button.style.horizontally_stretchable = true
  surface_name_button.style.font = "default-bold"
  surface_name_button.style.font_color = {0.85, 0.85, 0.85}
  surface_name_button.style.hovered_font_color = {0.85, 0.85, 0.85}
  surface_name_button.style.clicked_font_color = {0.85, 0.85, 0.85}
  surface_name_button.style.disabled_font_color = {0.85, 0.85, 0.85}
  surface_name_button.style.horizontal_align = "left"
  surface_name_button.mouse_button_filter = {"left-and-right"}
  local hide_button = header.add({
    type = "sprite-button",
    name = "lnp-hide-surface-" .. surface_index,
    sprite = "utility/close",
    style = "frame_action_button",
    tooltip = {"lnp.hide-surface"},
    tags = {lnp_action = "hide-surface", lnp_surface = surface_index},
  })
  hide_button.style.width = 18
  hide_button.style.height = 18
  local grid = row.add({
    type = "frame",
    name = "lnp-items",
    style = "slot_button_deep_frame",
    direction = "vertical",
  }).add({
    type = "table",
    name = "lnp-item-grid",
    column_count = SLOTS_PER_ROW,
  })
  grid.style.horizontal_spacing = 2
  grid.style.vertical_spacing = 2

  for slot_index = 1, slot_count do
    local slot = grid.add({
      type = "flow",
      name = "lnp-slot-flow-" .. slot_index,
      direction = "vertical",
    })
    local button = slot.add({
      type = "choose-elem-button",
      name = "lnp-slot-" .. slot_index,
      elem_type = "item",
      elem_value = data.slots[surface_index][slot_index],
      style = "slot_button",
      tags = {
        lnp_action = "select-item",
        lnp_surface = surface_index,
        lnp_slot = slot_index,
      },
    })
    button.tooltip = {"lnp.empty-slot-tooltip"}
    local count_label = slot.add({
      type = "label",
      name = "lnp-count-" .. slot_index,
      caption = "",
    })
    count_label.ignored_by_interaction = true
    count_label.style.width = 40
    count_label.style.height = 16
    count_label.style.top_margin = -16
    count_label.style.right_margin = 4
    count_label.style.horizontal_align = "right"
    count_label.style.vertical_align = "bottom"
    count_label.style.font = "default-small-bold"
  end

  return row, surface
end

local function rebuild_surface_row(player, frame, surface_index)
  local list = frame["lnp-content"]["lnp-scroll"]["lnp-surface-list"]
  local old_row = list["lnp-row-" .. surface_index]
  local index = old_row and old_row.get_index_in_parent()
  if old_row then
    old_row.destroy()
  end

  local row, surface = add_surface_row(player, list, surface_index, index)
  if row and surface then
    refresh_surface_row(player, surface, row)
  end
end

local function render_surface_rows(player, frame)
  local data = player_data(player)
  local list = frame["lnp-content"]["lnp-scroll"]["lnp-surface-list"]
  list.clear()

  for _, surface_index in ipairs(data.surfaces) do
    add_surface_row(player, list, surface_index)
  end

  refresh_surface_rows(player, frame)
  refresh_surface_dropdown(player, frame)
end

local function move_surface_to_target(data, list, source_surface, target_surface)
  local source_index
  local target_index
  for index, surface_index in ipairs(data.surfaces) do
    if surface_index == source_surface then
      source_index = index
    elseif surface_index == target_surface then
      target_index = index
    end
  end

  if not source_index or not target_index or source_index == target_index then
    return false
  end

  local step = source_index < target_index and 1 or -1
  while source_index ~= target_index do
    local next_index = source_index + step
    list.swap_children(source_index, next_index)
    data.surfaces[source_index], data.surfaces[next_index] =
      data.surfaces[next_index], data.surfaces[source_index]
    source_index = next_index
  end
  data.refresh_cursor = 0
  return true
end

local function set_reorder_handle(player, surface_index, selected)
  local frame = player.gui.screen[MOD .. "-frame"]
  local list = frame and frame.valid
    and frame["lnp-content"]["lnp-scroll"]["lnp-surface-list"]
  local row = list and list["lnp-row-" .. surface_index]
  local header = row and row["lnp-surface-header"]
  local button = header and header["lnp-reorder-surface-" .. surface_index]
  if button and button.valid then
    button.caption = selected and "●" or "|||"
  end
end

local function destroy_frame(player)
  local frame = player.gui.screen[MOD .. "-frame"]
  if frame then
    local data = storage.lnp and storage.lnp[player.index]
    local location = frame.location
    if data and location then
      data.frame_location = {x = location.x, y = location.y}
    end
    frame.destroy()
  end
end

local function build_frame(player)
  destroy_frame(player)
  local data = player_data(player)
  if not data.initialized then
    data.initialized = true
    data.surfaces[#data.surfaces + 1] = player.surface.index
  end

  local frame = player.gui.screen.add({
    type = "frame",
    name = MOD .. "-frame",
    direction = "vertical",
  })
  if data.frame_location then
    frame.auto_center = false
    frame.location = {
      x = data.frame_location.x,
      y = data.frame_location.y,
    }
  else
    frame.auto_center = true
  end

  local title = frame.add({type = "flow", name = "lnp-title"})
  title.style.horizontally_stretchable = true
  title.style.horizontal_spacing = 8
  title.add({
    type = "sprite",
    sprite = "item/storage-chest",
    style = "small_text_image",
  })
  local caption = title.add({
    type = "label",
    name = "lnp-caption",
    caption = {"lnp.title"},
    style = "frame_title",
  })
  caption.drag_target = frame
  local spacer = title.add({
    type = "empty-widget",
    style = "draggable_space_header",
  })
  spacer.style.height = 24
  spacer.style.horizontally_stretchable = true
  spacer.drag_target = frame
  title.add({
    type = "sprite-button",
    name = "lnp-close",
    sprite = "utility/close",
    style = "frame_action_button",
  })

  local content = frame.add({
    type = "frame",
    name = "lnp-content",
    style = "inside_shallow_frame",
    direction = "vertical",
  })
  local scroll = content.add({
    type = "scroll-pane",
    name = "lnp-scroll",
  })
  scroll.style.maximal_height = 900
  scroll.add({
    type = "flow",
    name = "lnp-surface-list",
    direction = "vertical",
  })
  content.add({
    type = "drop-down",
    name = "lnp-add-surface",
  })

  render_surface_rows(player, frame)
  data.visible = true
end

local function toggle_frame(player)
  local data = player_data(player)
  if data.visible and player.gui.screen[MOD .. "-frame"] then
    destroy_frame(player)
    data.visible = false
  else
    build_frame(player)
  end
end

script.on_init(function()
  storage.lnp = {}
end)

script.on_configuration_changed(function()
  storage.lnp = storage.lnp or {}
end)

script.on_event(defines.events.on_lua_shortcut, function(event)
  if event.prototype_name == "lnp-toggle-panel" then
    local player = game.get_player(event.player_index)
    if player then
      toggle_frame(player)
    end
  end
end)

script.on_event("lnp-toggle-panel", function(event)
  local player = game.get_player(event.player_index)
  if player then
    toggle_frame(player)
  end
end)

script.on_event(defines.events.on_gui_closed, function(event)
  if event.element and event.element.name == MOD .. "-frame" then
    local player = game.get_player(event.player_index)
    if player then
      destroy_frame(player)
      player_data(player).visible = false
    end
  end
end)

script.on_event(defines.events.on_gui_location_changed, function(event)
  local element = event.element
  if not element or not element.valid or element.name ~= MOD .. "-frame" then
    return
  end

  local player = game.get_player(event.player_index)
  if not player then
    return
  end

  local location = element.location
  if location then
    player_data(player).frame_location = {x = location.x, y = location.y}
  end
end)

script.on_event(defines.events.on_gui_selection_state_changed, function(event)
  if event.element.name ~= "lnp-add-surface" then
    return
  end

  local player = game.get_player(event.player_index)
  if not player then
    return
  end

  local data = player_data(player)
  local surface_index = data.add_surface_options[event.element.selected_index - 1]
  if not surface_index then
    return
  end

  data.surfaces[#data.surfaces + 1] = surface_index
  local frame = player.gui.screen[MOD .. "-frame"]
  if frame and frame.valid then
    local content = frame["lnp-content"]
    local scroll = content and content["lnp-scroll"]
    local list = scroll and scroll["lnp-surface-list"]
    if list and content["lnp-add-surface"] then
      local row, surface = add_surface_row(player, list, surface_index)
      if row and surface then
        refresh_surface_row(player, surface, row)
      end
      refresh_surface_dropdown(player, frame)
    else
      build_frame(player)
    end
  end
end)

script.on_event(defines.events.on_gui_elem_changed, function(event)
  local element = event.element
  if not element or not element.valid or not element.tags
    or element.tags.lnp_action ~= "select-item"
  then
    return
  end

  local player = game.get_player(event.player_index)
  if not player then
    return
  end

  local tags = element.tags
  local data = player_data(player)
  data.slots[tags.lnp_surface] = data.slots[tags.lnp_surface] or {}
  local slots = data.slots[tags.lnp_surface]
  local slot_count = data.slot_counts[tags.lnp_surface] or MIN_SLOTS_PER_SURFACE
  slots[tags.lnp_slot] = element.elem_value
  if element.elem_value and tags.lnp_slot == slot_count and slot_count < MAX_SLOTS_PER_SURFACE then
    data.slot_counts[tags.lnp_surface] = slot_count + SLOTS_PER_ROW
    local frame = player.gui.screen[MOD .. "-frame"]
    if frame and frame.valid then
      render_surface_rows(player, frame)
      local surface = find_surface(tags.lnp_surface)
      local row = frame["lnp-content"]["lnp-scroll"]["lnp-surface-list"]["lnp-row-" .. tags.lnp_surface]
      if surface and row then
        refresh_surface_row(player, surface, row)
      end
    end
    return
  end

  local frame = player.gui.screen[MOD .. "-frame"]
  local row = frame and frame["lnp-content"]["lnp-scroll"]["lnp-surface-list"]["lnp-row-" .. tags.lnp_surface]
  local surface = find_surface(tags.lnp_surface)
  if frame and frame.valid and row and surface then
    refresh_surface_row(player, surface, row)
  end
end)

script.on_nth_tick(1, process_surface_dropdown_scans)

script.on_event(defines.events.on_gui_click, function(event)
  local element = event.element
  if not element or not element.valid then
    return
  end

  local player = game.get_player(event.player_index)
  if not player then
    return
  end

  local data = player_data(player)
  if element.name == "lnp-close" then
    data.reorder_surface = nil
    destroy_frame(player)
    data.visible = false
    return
  end

  local tags = element.tags
  if data.reorder_surface then
    if tags
      and event.button == defines.mouse_button_type.left
      and not event.shift
      and (tags.lnp_action == "copy-paste-surface"
        or tags.lnp_action == "reorder-surface")
    then
      local source_surface = data.reorder_surface
      local target_surface = tags.lnp_surface
      if source_surface == target_surface then
        data.reorder_surface = nil
        set_reorder_handle(player, source_surface, false)
      else
        local frame = player.gui.screen[MOD .. "-frame"]
        local list = frame and frame.valid
          and frame["lnp-content"]["lnp-scroll"]["lnp-surface-list"]
        if not list or not move_surface_to_target(data, list, source_surface, target_surface) then
          data.reorder_surface = nil
          set_reorder_handle(player, source_surface, false)
          return
        end
        data.reorder_surface = nil
        set_reorder_handle(player, source_surface, false)
      end
      return
    end

    local source_surface = data.reorder_surface
    data.reorder_surface = nil
    set_reorder_handle(player, source_surface, false)
  end

  if not tags then
    return
  end

  if tags.lnp_action == "copy-paste-surface"
    and (element.name == "lnp-surface-name"
      or element.name == "lnp-surface-name-" .. tags.lnp_surface)
  then
    if not event.shift then
      return
    end

    if event.button == defines.mouse_button_type.right then
      local surface_slots = data.slots[tags.lnp_surface] or {}
      local slot_count = normalized_slot_count(data.slot_counts[tags.lnp_surface])
      local copied_slots = {}
      for slot_index = 1, slot_count do
        copied_slots[slot_index] = surface_slots[slot_index]
      end
      data.copied_slots = copied_slots
      data.copied_slot_count = slot_count
    elseif event.button == defines.mouse_button_type.left
      and data.copied_slots
      and data.copied_slot_count
    then
      local copied_slots = {}
      for slot_index = 1, data.copied_slot_count do
        copied_slots[slot_index] = data.copied_slots[slot_index]
      end
      data.slots[tags.lnp_surface] = copied_slots
      data.slot_counts[tags.lnp_surface] = data.copied_slot_count
      local frame = player.gui.screen[MOD .. "-frame"]
      if frame and frame.valid then
        rebuild_surface_row(player, frame, tags.lnp_surface)
      end
    end
  elseif tags.lnp_action == "hide-surface"
    and element.name == "lnp-hide-surface-" .. tags.lnp_surface
    and event.button == defines.mouse_button_type.left
  then
    for index, surface_index in ipairs(data.surfaces) do
      if surface_index == tags.lnp_surface then
        table.remove(data.surfaces, index)
        break
      end
    end
    data.refresh_cursor = 0
    local frame = player.gui.screen[MOD .. "-frame"]
    if frame and frame.valid then
      local list = frame["lnp-content"]["lnp-scroll"]["lnp-surface-list"]
      local row = list["lnp-row-" .. tags.lnp_surface]
      if row and row.valid then
        row.destroy()
      end
      refresh_surface_dropdown(player, frame)
    end
  elseif tags.lnp_action == "reorder-surface"
    and event.button == defines.mouse_button_type.left
  then
    data.reorder_surface = tags.lnp_surface
    set_reorder_handle(player, tags.lnp_surface, true)
  elseif tags.lnp_action == "select-item"
    and event.button == defines.mouse_button_type.middle
  then
    data.slots[tags.lnp_surface] = data.slots[tags.lnp_surface] or {}
    local slots = data.slots[tags.lnp_surface]
    local was_filled = slots[tags.lnp_slot] ~= nil
    slots[tags.lnp_slot] = nil
    element.elem_value = nil
    local slot_count = data.slot_counts[tags.lnp_surface] or MIN_SLOTS_PER_SURFACE
    local new_slot_count = slot_count
    if was_filled and slot_count > MIN_SLOTS_PER_SURFACE then
      local last_row_empty = true
      for slot_index = slot_count - SLOTS_PER_ROW + 1, slot_count do
        if slots[slot_index] then
          last_row_empty = false
          break
        end
      end
      if last_row_empty then
        new_slot_count = slot_count - SLOTS_PER_ROW
      end
    end
    if new_slot_count ~= slot_count then
      data.slot_counts[tags.lnp_surface] = new_slot_count
      local frame = player.gui.screen[MOD .. "-frame"]
      if frame and frame.valid then
        render_surface_rows(player, frame)
        local surface = find_surface(tags.lnp_surface)
        local row = frame["lnp-content"]["lnp-scroll"]["lnp-surface-list"]["lnp-row-" .. tags.lnp_surface]
        if surface and row then
          refresh_surface_row(player, surface, row)
        end
      end
      return
    end
    local frame = player.gui.screen[MOD .. "-frame"]
    local row = frame and frame["lnp-content"]["lnp-scroll"]["lnp-surface-list"]["lnp-row-" .. tags.lnp_surface]
    local surface = find_surface(tags.lnp_surface)
    if frame and frame.valid and row and surface then
      refresh_surface_row(player, surface, row)
    end
  end
end)

script.on_nth_tick(REFRESH_INTERVAL, function()
  for _, player in pairs(game.players) do
    local data = player_data(player)
    local frame = player.gui.screen[MOD .. "-frame"]
    if data.visible and frame and frame.valid then
      local content = frame["lnp-content"]
      local scroll = content and content["lnp-scroll"]
      local list = scroll and scroll["lnp-surface-list"]
      local first_row
      local first_grid
      local needs_slot_upgrade = false
      if list then
        for _, surface_index in ipairs(data.surfaces) do
          if data.slot_counts[surface_index]
            ~= normalized_slot_count(data.slot_counts[surface_index])
          then
            needs_slot_upgrade = true
          end
          if not first_row then
            first_row = list["lnp-row-" .. surface_index]
            first_grid = first_row and first_row["lnp-items"]
          end
        end
      end

      if content and list and content["lnp-add-surface"]
        and (not first_row
          or (first_row["lnp-surface-header"] and first_grid and first_grid["lnp-item-grid"]))
        and not needs_slot_upgrade
      then
        refresh_surface_rows(player, frame)
      else
        build_frame(player)
      end
    end
  end
end)
