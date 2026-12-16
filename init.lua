local Dora = require("Dora")

local GodotNode = assert(Dora.GodotNode, "Shouwang requires Dora SSR with Godot support.")
local unsupported = GodotNode.getUnsupportedReason()
assert(unsupported == "", unsupported)

local projectPath = Dora.Path:getScriptPath(...)
local initialWidth, initialHeight = 1152, 720
local game = Dora.GodotNode(projectPath, "", initialWidth, initialHeight, 3)
assert(game, "Dora could not load the Shouwang Godot project.")
game:addTo(Dora.Director.ui)

local lastScale = 0
local function fitToWindow()
    local screen = Dora.App.visualSize
    local viewport = game.viewportSize
    local width = viewport.width > 0 and viewport.width or initialWidth
    local height = viewport.height > 0 and viewport.height or initialHeight
    local scale = math.min(screen.width / width, screen.height / height)
    if scale > 0 and scale ~= lastScale then
        game.scaleX = scale
        game.scaleY = scale
        lastScale = scale
    end
end

fitToWindow()
game:schedule(function()
    if not game.running and game.lastError ~= "" then
        Dora.Log("Warn", "Shouwang: " .. game.lastError)
        return true
    end
    fitToWindow()
    return false
end)
