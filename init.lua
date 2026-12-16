local Dora = require("Dora")

local function startupError(message, reason)
    Dora.Log("Warn", "Shouwang: " .. (reason or message))
    local label = Dora.Label("sarasa-mono-sc-regular", 22)
    if label then
        label.text = message
        label.textWidth = math.max(200, Dora.App.visualSize.width - 64)
        label:addTo(Dora.Director.ui)
    end
end

local GodotNode = Dora.GodotNode
local unsupported = GodotNode and GodotNode.getUnsupportedReason()
if not GodotNode or unsupported ~= "" then
    return startupError("请使用带 Godot 运行时的 Dora SSR 1.10.2。Windows 请使用 OpenGL 版。", unsupported)
end

-- A clean repository has no Godot editor import cache. The PCK includes
-- imported textures, the script class index and resource remaps.
local projectPath = Dora.Path:getScriptPath(...)
local pack = Dora.Path(projectPath, "runtime", "shouwang.pck")
if not Dora.Content:exist(pack) then
    return startupError("缺少 runtime/shouwang.pck，请下载完整工程或按 README 重新导出。")
end
local initialWidth, initialHeight = 1152, 720
local game = Dora.GodotNode(pack, "", initialWidth, initialHeight, 3)
if not game then
    return startupError("无法加载《守望》。请检查运行包和 Dora 的 Godot 运行时。")
end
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
        startupError("《守望》启动失败。请检查运行包和 Dora 日志。", game.lastError)
        return true
    end
    fitToWindow()
    return false
end)
