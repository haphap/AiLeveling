local root=assert(arg[1])
local A,db=dofile(root.."/tools/quest_runtime.lua")
local faction=arg[3]

local checked,located=0,0
for _,id in ipairs(A.Data.ids) do
 local q=A.Data:GetQuest(id)
 local trigger=db.Quest.Get(id,"triggerEnd")
 if trigger then
  checked=checked+1
  local s={faction=faction,quests={},completed={}}
  local descriptions,positions=A.Data:ReferenceObjectiveTargets(q,s)
  local events,credit={},nil
  for index,o in ipairs(descriptions) do
   local p=positions[index]
   if o.type=="event" then events[#events+1]=index
   elseif p and (p.sourceKind=="interaction" or p.sourceKind=="itemUse") then credit=index end
  end
  local point=A.Data:TriggerTarget(q,s)
  if #events~=1 or id==84213 then
   -- A credited interaction already represents the event. Multi-trigger quests
   -- must resolve each separate exploration instead of repeating the first pin.
   if id==84213 then
    local p=assert(positions[events[1]],id)
    assert(p.sourceKind=="interaction" and p.map==(faction=="Alliance" and 1436 or 1420) and p.sourceAreaId==(faction=="Alliance" and 40 or 85),id)
    credit=events[1]
   elseif #events==0 then
    assert(credit and point and point.map==positions[credit].map and point.x==positions[credit].x and point.y==positions[credit].y,id)
    events[1]=credit
   end
   s.quests[id]={objectives=descriptions}
   for _,index in ipairs(events) do
    local p=assert(positions[index],id)
    assert(index==credit or descriptions[index].areaTriggerId and p.sourceKind=="trigger",id)
    local live
    for _,v in ipairs(A.Data:ObjectiveTargets(q,s)) do if v.objectiveIndex==index then live=v end end
    assert(live and live.map==p.map and live.x==p.x and live.y==p.y,id)
    descriptions[index].finished=true
    for _,v in ipairs(A.Data:ObjectiveTargets(q,s)) do assert(v.objectiveIndex~=index,id) end
   end
   assert(not s.quests[id].ready and not s.completed[id])
   located=located+1
  elseif point then
   local eventIndex=events[1]
   located=located+1
   local matched=false
   for area,spawns in pairs(trigger[2] or {}) do
    if A.Data.maps[area]==point.map then
     for _,raw in ipairs(spawns) do
      if point.approximate then
       if raw[1]==-1 and raw[2]==-1 and (not raw[3] or raw[3]==0) then matched=true end
      elseif math.abs(point.x-raw[1]/100)<0.000001 and math.abs(point.y-raw[2]/100)<0.000001 then matched=true end
     end
    end
   end
   assert(matched,"event destination not in actual trigger coordinates: "..id)
   assert(positions[eventIndex].sourceKind=="trigger")
   s.quests[id]={objectives={{type="event",text="实际日志语言独立",finished=false}}}
   local action=A.Data:Target(q,s)
   assert(action.sourceKind=="trigger" and action.objectiveIndex==1 and not action.targetId)
   local stages=A.TaskGuide.Stages(q,s,A.Data,{kind="objective",position=action,objectiveIndex=1})
   assert(stages[1].position.sourceKind=="trigger")
   assert(not s.quests[id].ready and not s.completed[id])
   s.quests[id].objectives[1].finished=true
   assert(#A.Data:ObjectiveTargets(q,s)==0)
   s.quests[id].ready=true;local finish=A.Data:Target(q,s)
   assert(not finish or finish.sourceKind~="trigger")
   print(table.concat({"located",id,q.title,point.map,point.x,point.y,point.approximate and "area" or "precise"},"\t"))
  else
   print(table.concat({"unlocated",id,q.title},"\t"))
  end
 end
end
assert(checked>0 and located>0)
print(string.format("PASS %d/%d trigger tasks located",located,checked))
