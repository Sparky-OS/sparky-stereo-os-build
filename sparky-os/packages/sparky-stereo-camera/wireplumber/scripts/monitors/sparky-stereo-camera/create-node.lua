-- The Camera page's V4L2 node hook (sparky-stereo-camera, row 682): a camera is made through PipeWire's video adapter with
-- its FFmpeg converter, so a program that takes only uncompressed video gets the camera's held mode (the session's, set on
-- the Camera page) decoded for it, and a program that takes the held format gets it as the camera sends it.
-- It runs before WirePlumber's own hook (monitors/v4l2/create-node.lua of WirePlumber 0.5.19, whose steps it follows) and
-- stops that hook only once its own node is made. When the adapter or its converter cannot be made, the reason is put on
-- the node's properties (sparky.camera.converter.error, which the Camera page says) and WirePlumber's own hook makes the
-- camera as it does without this package. A rule can keep a camera out of the converter: sparky.camera.converter = false.
--
-- Copyright © 2023 Collabora Ltd. (the steps of WirePlumber's own hook)
--    the hook of WirePlumber by Ashok Sidipotu, as its file names him
-- Copyright © 2026 Daniel Campos Ramos (the adapter and the hand-over to WirePlumber's own hook)
--
-- SPDX-License-Identifier: MIT

cutils = require ("common-utils")

log = Log.open_topic ("s-monitors-v4l2")

config = {}
config.rules = Conf.get_section_as_json ("monitor.v4l2.rules", Json.Array {})

local CONVERTER = "video.convert.ffmpeg"

AsyncEventHook {
  name = "sparky-stereo-camera/create-node",
  after = "monitor/v4l2/name-node",
  before = "monitor/v4l2/create-node",
  interests = {
    EventInterest {
      Constraint { "event.type", "=", "create-v4l2-device-node" },
    },
  },
  steps = {
    start = {
      next = "none",
      execute = function (event, transition)
        local properties = event:get_data ("node-properties")
        local parent = event:get_subject ()
        local id = event:get_data ("node-sub-id")

        -- the rules of the JSON .conf files, as WirePlumber's own hook applies them
        local p = JsonUtils.match_rules_update_properties (config.rules, properties)

        -- a disabled camera, or one kept out of the converter: WirePlumber's own hook as it is
        if cutils.parseBool (p ["node.disabled"]) or
            (p ["sparky.camera.converter"] ~= nil and not cutils.parseBool (p ["sparky.camera.converter"])) then
          transition:advance ()
          return
        end

        local function without (reason)
          log:warning ("V4L2 node " .. tostring (p ["node.name"]) ..
              ": the video adapter with " .. CONVERTER .. " could not be made (" .. reason ..
              "); WirePlumber makes the camera without it")
          properties ["sparky.camera.converter.error"] = reason
          event:set_data ("node-properties", properties)
          transition:advance ()
        end

        local a = {}
        for k, v in pairs (p) do a [k] = v end
        a ["video.adapt.converter"] = CONVERTER
        a ["sparky.camera.converter"] = CONVERTER
        -- The camera stops when its last program ends, as a camera made without the adapter does (row 682, continuation 9).
        -- WirePlumber makes V4L2 nodes with node.pause-on-idle = false, so nothing reaches the node when it goes idle; a node
        -- made without the adapter stops anyway, because PipeWire clears its port's format at its last link's release, but
        -- through the adapter that clear reaches only the converter, and the camera streamed until WirePlumber's suspend,
        -- five seconds later. PipeWire's own node.suspend-on-idle suspends the node when it goes from running to idle: the
        -- adapter's Suspend stops and unconfigures the camera, and its next Start negotiates the camera again, so the camera
        -- opens with the mode the Camera page set. A rule's own value is kept. It needs PipeWire +stereo3d11 (continuation
        -- 10): before it a link made to the suspended node read the camera's modes once for every format the program offered
        -- and stayed "negotiating" for seconds (Kamoso's video broke), and the converter kept a cleared side's format, which
        -- left a program's own mode to the next program.
        if a ["node.suspend-on-idle"] == nil then
          a ["node.suspend-on-idle"] = "true"
        end
        local node = Node ("adapter", a)
        if node == nil then
          without ("the adapter factory made no node")
          return
        end
        node:activate (Features.ALL, function (n, e)
          if e ~= nil then
            without (tostring (e))
            return
          end
          parent:store_managed_object (id, n)
          event:stop_processing ()
          transition:advance ()
        end)
      end
    },
  },
}:register ()
