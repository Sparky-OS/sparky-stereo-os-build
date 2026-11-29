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
--   * whenever its list of profiles changes, the first available profile of the order is set.
-- A profile the person chose stays: one WirePlumber stored for the device (state "default-profile") or the current one when
-- it was set as the person's (save). Headsets, speakers and phones are not touched.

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
