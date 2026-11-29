-- Created by Daniel Ramos (Capitain Jack) and Paweł "pavroo" Pijanowski 2026/11/29
-- Copyright 2026 under the GNU GPL3 License
-- Sound between two computers over Bluetooth uses a music codec, never the headset (call) profile by itself (row 990; Daniel,
-- 2026-11-28: "transmit using the best codec as well, not \"headset\" low quality - either my prefered or acc"; SBC-XQ is
-- his preferred, "that's the default only between computers, or when a user chooses it for a headset").
-- 51-sparky-stereo-bluetooth-computers.conf gives computers their profile order, which WirePlumber applies only when the
-- device appears. Bluetooth settings' Connect brings the hands-free profile first: WirePlumber then finds none of the order
-- and takes the call profile, and when A2DP arrives its Bluetooth autoswitch restores its own first A2DP profile (aptX HD),
-- not the order. So, for a Bluetooth device whose class of device is a computer (major class 1):
--   * while none of the order's profiles is available, the device gets no profile ("off") instead of the call profile;
--     the order ends with audio-gateway, the profile through which this computer receives what the other one sends
--     (without it a computer that only receives stayed off and played nothing of what the other person sent);
--   * whenever its list of profiles changes, the first available profile of the order is set.
-- A profile the person chose stays: one WirePlumber stored for the device (state "default-profile") or the current one when
-- it was set as the person's (save). Headsets, speakers and phones are not touched.
-- And another computer's Bluetooth nodes never become a default output or input by themselves (row 990, Daniel 2026-11-28:
-- "permission is granted, but not actionated"): WirePlumber ranks Bluetooth nodes 1010 and 2010, one above a machine's first
-- analog card (1009 and 2009), so on a machine whose person never chose a default, the computer that pressed Connect and the
-- one that did not both moved their default output, and the first its default input, to the other computer. After
-- WirePlumber's best-node choice, when that choice is another computer's node and nothing the person chose put it there
-- (their configured default, their stored history and the headset hook all rank above 15000), the best node that is not
-- another computer's is taken instead; with none, the default is left unset rather than given to the other computer.

local cutils = require ("common-utils")
local log = Log.open_topic ("s-sparky-bt-computers")

local rules = Conf.get_section_as_json ("device.profile.priority.rules", Json.Array {})

local function is_computer (device)
  if device.properties ["device.api"] ~= "bluez5" then
    return false
  end
  local n = tonumber (device.properties ["api.bluez5.class"] or "")
  return n ~= nil and ((n >> 8) & 0x1f) == 0x01
end

local function order (device)
  local props = JsonUtils.match_rules_update_properties (rules, device.properties)
  local p = props ["priorities"]
  return p and Json.Raw (p):parse () or nil
end

local function chosen_by_the_person (device)
  local name = device.properties ["device.name"]
  local stored = name and State ("default-profile"):load () [name]
  if stored then
    return true
  end
  for p in device:iterate_params ("Profile") do
    local current = cutils.parseParam (p, "Profile")
    if current and current.save then
      return true
    end
  end
  return false
end

local function profiles (device)
  local list = {}
  for p in device:iterate_params ("EnumProfile") do
    local profile = cutils.parseParam (p, "EnumProfile")
    if profile then
      list [#list + 1] = profile
    end
  end
  return list
end

local function first_of_order (device)
  local wanted = order (device)
  if not wanted then
    return nil
  end
  local list = profiles (device)
  for _, name in ipairs (wanted) do
    for _, profile in ipairs (list) do
      if profile.name == name and profile.available ~= "no" then
        return profile
      end
    end
  end
  return nil
end

local function off_profile (device)
  for _, profile in ipairs (profiles (device)) do
    if profile.name == "off" then
      return profile
    end
  end
  return nil
end

local function current_index (device)
  for p in device:iterate_params ("Profile") do
    local current = cutils.parseParam (p, "Profile")
    if current then
      return current.index, current.name
    end
  end
  return nil, nil
end

-- when the device appears: with none of the order available, no profile rather than the call profile
SimpleEventHook {
  name = "sparky-stereo/bluetooth-computer-no-call-profile-by-itself",
  after = "device/find-preferred-profile",
  before = "device/find-best-profile",
  interests = {
    EventInterest {
      Constraint { "event.type", "=", "select-profile" },
    },
  },
  execute = function (event)
    if event:get_data ("selected-profile") then
      return
    end
    local device = event:get_subject ()
    if not is_computer (device) then
      return
    end
    local off = off_profile (device)
    if off then
      log:info (device, "another computer with none of its music profiles yet: no profile rather than the call profile")
      event:set_data ("selected-profile", off)
    end
  end
}:register ()

-- whenever the device's profiles change (A2DP connecting after hands-free, both directions connecting)
SimpleEventHook {
  name = "sparky-stereo/bluetooth-computer-profile-order",
  interests = {
    EventInterest {
      Constraint { "event.type", "=", "device-params-changed" },
      Constraint { "event.subject.param-id", "=", "EnumProfile" },
    },
  },
  execute = function (event)
    local device = event:get_subject ()
    if not is_computer (device) or chosen_by_the_person (device) then
      return
    end
    local index, name = current_index (device)
    -- PipeWire does not switch the codec of a link whose other direction is connected too (a2dp-duplex-*; bluez5-device.c
    -- set_profile()), and a request removes the nodes and releases the transports before it is refused: a duplex link keeps
    -- the codec it was set up with (BlueZ sets up a computer's link on AAC or SBC, never aptX HD)
    if name and name:find ("^a2dp%-duplex") then
      return
    end
    local target = first_of_order (device)
    if target == nil then
      if name and name:find ("^headset%-head%-unit") then
        target = off_profile (device)
      end
      if target == nil then
        return
      end
    end
    if target.index == index then
      return
    end
    log:info (device, string.format ("another computer: profile %s instead of %s", target.name, tostring (name)))
    device:set_params ("Profile", Pod.Object {
      "Spa:Pod:Object:Param:Profile", "Profile",
      index = target.index,
      save = false,
    })
  end
}:register ()

-- another computer's nodes never become a default by themselves
local function node_is_another_computer (np)
  if not tostring (np ["node.name"] or ""):find ("^bluez") then
    return false
  end
  local id = tonumber (np ["device.id"] or "")
  if not id then
    return false
  end
  local device = cutils.get_object_manager ("device"):lookup {
    Constraint { "bound-id", "=", id, type = "gobject" },
  }
  return device ~= nil and is_computer (device)
end

local nutils = require ("node-utils")

SimpleEventHook {
  name = "sparky-stereo/bluetooth-computer-never-default-by-itself",
  after = "default-nodes/find-best-default-node",
  before = "default-nodes/apply-default-node",
  interests = {
    EventInterest {
      Constraint { "event.type", "=", "select-default-node" },
    },
  },
  execute = function (event)
    local selected = event:get_data ("selected-node")
    if not selected or (event:get_data ("selected-node-priority") or 0) > 15000 then
      return
    end
    local available = event:get_data ("available-nodes")
    available = available and available:parse ()
    if not available then
      return
    end
    local def_type = event:get_properties () ["default-node.type"]
    local chosen
    for _, np in ipairs (available) do
      if np ["node.name"] == selected then
        chosen = np
      end
    end
    if not chosen or not node_is_another_computer (chosen) then
      return
    end
    local best, best_rank
    for _, np in ipairs (available) do
      local media_class = np ["media.class"] or ""
      if not node_is_another_computer (np) and not (media_class == "Audio/Sink" and def_type == "audio.source") then
        local rank = nutils.get_node_ranking (np)
        if best == nil or nutils.compare_nodes (rank, best_rank) then
          best, best_rank = np ["node.name"], rank
        end
      end
    end
    log:info (string.format ("%s is another computer's: the default %s stays %s", selected, tostring (def_type), tostring (best)))
    event:set_data ("selected-node", best)
    event:set_data ("selected-node-priority", best_rank and best_rank.priority or 0)
  end
}:register ()
