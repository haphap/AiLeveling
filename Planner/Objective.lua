local _,A=...
-- The quest log may credit a conversation as a kill. All consumers use the same semantics.
function A.ObjectiveAction(goal)
    if not goal then return end
    if goal.areaTriggerId and goal.areaTriggerId>0 then return "location" end
    local kind=goal.type or goal.objectiveType
    -- Some conversations are logged as monster or event credit. Only use
    -- the speech bubble when the objective itself calls for talking.
    local text=goal.text
    if type(text)=="string" and (kind=="monster" or kind=="event" or goal.targetKind=="npc" or goal.targetKind=="killcredit") and
        (text:match("^与.-交谈") or text:match("^和.-交谈") or text:match("^与.-对话") or text:match("^[Ss]peak to ") or text:match("^[Tt]alk to ")) then
        return "talkto"
    end
    if goal.useItem or goal.position and goal.position.useItem then return "spell" end
    return kind or goal.targetKind
end
