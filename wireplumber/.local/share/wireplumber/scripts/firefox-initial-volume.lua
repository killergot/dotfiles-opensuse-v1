-- Initialize new Firefox playback streams without restoring per-video state.
-- Subsequent mixer changes are left alone.
local cutils = require("common-utils")

SimpleEventHook {
  name = "node/firefox-initial-volume",
  after = { "node/restore-stream" },
  interests = {
    EventInterest {
      Constraint { "event.type", "=", "node-added" },
      Constraint { "media.class", "=", "Stream/Output/Audio" },
      Constraint { "node.name", "=", "Firefox" },
    },
  },
  execute = function(event)
    local node = event:get_subject()
    for param in node:iterate_params("EnumFormat") do
      local format = cutils.parseParam(param, "EnumFormat")
      if format and type(format.channels) == "number" and format.channels > 0 then
        local volumes = { "Spa:Float" }
        for _ = 1, format.channels do
          table.insert(volumes, 1.0)
        end
        node:set_param("Props", Pod.Object {
          "Spa:Pod:Object:Param:Props", "Props",
          channelVolumes = Pod.Array(volumes),
        })
        return
      end
    end
  end,
}:register()
