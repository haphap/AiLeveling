local _, A = ...
A.UI.Plan = {}
local UI=A.UI.Plan

function UI:Choose(candidate,revision)
    local ok,reason=A.Selection.CanChoose(candidate,revision)
    if not ok then return false,reason end
    if candidate.requiresAcceptance then
        return A.Dungeon:StartTaskBatch(candidate.dungeonId)
    end
    return A.Selection:Lock(candidate,revision)
end
