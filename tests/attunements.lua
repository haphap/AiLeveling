return function(test,eq,F)
    local A={}
    for _,f in ipairs({"Data/Attunements","Planner/Attunements","Planner/Eligibility","Planner/Selection","Planner/Planner"}) do
        assert(loadfile(f..".lua"))("AiLeveling",A)
    end
    local G=A.Attunements
    local function state(faction)
        local s=F.State()
        s.faction,s.level,s.completionKnown=faction,60,true
        return s
    end
    test("黑龙开门保留阵营与并行试炼，已接后段可从中途继续",function()
        local s=state("Horde")
        local h=G.Find("onyxia-h",s.faction)
        eq(G.Find("onyxia-a",s.faction),nil)
        eq(G.Progress(h,s).next.id,98325)
        s.quests[6584]={title="试炼",ready=true}
        local p=G.Progress(h,s)
        eq(p.next.id,6584);eq(p.status,"可交付")
        s.quests[6584]=nil;s.completed[6584]=true
        eq(G.Progress(h,s).next.id,6582)
        s.completed[6582]=true;s.completed[6583]=true
        eq(G.Progress(h,s).next.id,6585)
    end)
    test("接受即获钥匙、银行保管和丢失钥匙分别提示",function()
        local s=state("Horde")
        local g=G.Find("sewer",s.faction)
        s.quests[96984]={}
        eq(G.Progress(g,s).status,"待取回")
        s.bags[277507]=1
        eq(G.Progress(g,s).done,true)
        s.bags={};s.accessItems={[277507]="bank"}
        local p=G.Progress(g,s);eq(p.done,false);eq(p.status,"在银行")
        s.quests={};s.accessItems={};s.completed[96984]=true
        eq(G.Progress(g,s).status,"待取回")
        s.completionKnown=false
        eq(G.Progress(g,s).status,"正在读取角色进度")
    end)
    test("60 级召唤物指引在背包变更后从掉落推进到使用",function()
        local s=state("Alliance");s.attunement="mallet"
        A.Dungeon={TaskApproach=function(step) return step end}
        local r=A.Planner.Build(s,{},{});eq(r.fallback.position.map,1425);eq(r.fallback.targetId,7996)
        s.bags[9241]=1;r=A.Planner.Build(s,{},{});eq(r.fallback.position.y,0.778)
        s.bags={[9240]=1};r=A.Planner.Build(s,{},{})
        assert(r.fallback.text:find("已完成"));eq(r.complete,nil)
        s.attunement=nil;eq(A.Planner.Build(s,{},{}).complete,true)
    end)
    test("已弃用的门槛和未开放团本不会接管行程，切换回练级可清除追踪",function()
        local s=state("Alliance")
        A.state,A.char,A.Navigation,A.State,A.ready,A.indexReady=s,{locked=99},{manual={}},{Refresh=function() end},true,true
        eq(G.Start("naxx"),false);eq(A.char.locked,99)
        eq(G.Start("spire-entry"),false);eq(A.char.locked,99)
        eq(G.Start("workshop"),true);eq(A.char.locked,nil);eq(A.char.attunement,"workshop")
        eq(A.Navigation.manual,nil)
        A.Selection:Automatic();eq(A.char.attunement,nil)
        s.completed[7487]=true
        eq(G.Progress(G.Find("core",s.faction),s).done,true)
    end)
end
