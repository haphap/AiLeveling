return function(test,eq,F,A,plan)
test("地形批量测距按码换算，离开地图后不接收旧回调",function()
    local B={Navigation=F.Navigation,char={},state=F.State()}
    assert(loadfile("Planner/ShortestPath.lua"))("AiLeveling",B)
    local old,combat=ShortestPathForever,InCombatLockdown
    local callbacks,cancelled,changes={},0,0
    B.Replan=function() changes=changes+1 end
    InCombatLockdown=function() return false end
    ShortestPathForever={API={EstimateWalks=function(_,_,targets,callback)
        eq(#targets,1);table.insert(callbacks,callback)
        return function() cancelled=cancelled+1 end
    end}}
    local P,s=B.ShortestPath,B.state
    local function batch(map)
        s.position={map=map,x=0,y=0}
        local target={map=map,x=.1,y=0}
        P:BeginCosts(s)
        local seconds=P:WalkSeconds(s.position,target,s,10)
        P:WalkSeconds(s.position,target,s,10)
        P:RequestCosts(s.walkSearch)
        return seconds
    end
    batch(1);batch(2);eq(cancelled,1)
    callbacks[1]({700});eq(changes,0)
    callbacks[2]({210});eq(changes,1)
    eq(batch(2),30);eq(#callbacks,2)
    ShortestPathForever,InCombatLockdown=old,combat
end)
test("速度或跨世界距离未知时保留未知而原地移动为零",function()
    local p,q={map=1,x=0,y=0},{map=2,x=0,y=0}
    eq(A.Travel.Walk(p,p,{}),0)
    eq(A.Travel.Walk(p,q,{runSpeed=0},{Distance=function() return 700 end}),nil)
    eq(A.Travel.Walk(p,q,{runSpeed=7},{Distance=function() return nil end}),nil)
end)
test("耗时未知时相邻区域的近任务仍按直线距离排序",function()
    local B={Navigation={Distance=function(_,a,b)
        if a.map==3 or b.map==3 then return end
        return math.abs(a.x-b.x)*1000
    end},Travel=A.Travel}
    assert(loadfile("Planner/TaskGuide.lua"))("AiLeveling",B)
    assert(loadfile("Planner/Planner.lua"))("AiLeveling",B)
    local s=F.State();s.position={map=1,x=0,y=0};s.quests={[1]={},[2]={},[3]={}}
    local function choice(id,map,x)
        local p={map=map,x=x,y=0}
        return {questId=id,actions={{position=p}},stages={{position=p}},stagesComplete=true,work={missing=1}}
    end
    local far,near,other=choice(1,1,0.8),choice(2,2,0.1),choice(3,3,0.01)
    local order=B.Planner.TaskOrder(s,{far,other,near})
    eq(order[1],near);eq(order[2],far);eq(order[3],other)
    eq(order[1].orderBasis,"movement-time")
    near.stagesComplete=false
    order=B.Planner.TaskOrder(s,{far,other,near})
    eq(order[1],near);eq(order[1].orderBasis,"geometry")
    near.stagesComplete=true
    s.locked=1;eq(B.Planner.TaskOrder(s,{far,other,near})[1],far)
end)

end
