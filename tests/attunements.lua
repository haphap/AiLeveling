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
    test("T0.5 分阵营续接，银行取回、交付与两次职业召唤分别推进",function()
        for _,file in ipairs({"Data/Dungeons","Data/DungeonLoot","Data/RaidLoot","Planner/Endgame","Planner/SetQuests"}) do
            assert(loadfile(file..".lua"))("AiLeveling",A)
        end
        local s=state("Horde")
        s.class,s.classMask,s.raceMask,s.clientVersion="PALADIN",2,2,"1.60.1"
        local data=F.Data({});data.db={}
        data.GetQuest=function(_,id) return F.Quest(id) end
        A.char={attunement="t05"}
        local g=A.SetQuests.Guide(s)
        eq(g.steps[1],97411);eq(g.steps[29],97414)
        s.level=57;eq(A.SetQuests.Offer(s,data),nil)
        s.level=58;G.Snapshot(s)
        eq(A.SetQuests.Offer(s,data),nil)
        local p=G.Progress(g,s,data)
        eq(p.stage,1);eq(p.missing,16722);eq(p.source.instanceId,289)
        s.quests[97411]={};s.bags[22381]=15;s.accessItems[16722]="bank"
        p=G.Progress(g,s,data)
        assert(p.bank and A.SetQuests.Action(g,p,s,data).text:find("银行"))
        s.equipment[9]={id=16722};G.Snapshot(s)
        eq(G.Progress(g,s,data).missing,nil)
        s.quests[97411].ready=true;eq(G.Progress(g,s,data).status,"可交付")
        s.quests={};s.completed[97411]=true;eq(G.Progress(g,s,data).next.id,8923)
        s.quests[8969]={};p=G.Progress(g,s,data)
        eq(#p.setItems,2);eq(p.missing,nil)
        s.accessItems[16727]="bank";eq(#G.Progress(g,s,data).setItems,1)
        eq(p.stage,4);assert(p.tip:find("通灵学院"))
        s.quests={[8989]={}};assert(G.Progress(g,s,data).tip:find("黑石塔下层"))
        s.quests={};s.completed[97414]=true;G.Snapshot(s)
        assert(not s.attunement and not A.char.attunement and not A.SetQuests.Offer(s,data))
        s=state("Alliance");s.class="SHAMAN"
        eq(A.SetQuests.Guide(s).steps[29],97450)
        s.level=58
        eq(A.SetQuests.Offer(s,data).questId,97447)
        s.level=60
        eq(A.Planner.Build(s,data,{}).setOffer.questId,97447)
        s.skipped={[97447]="ignored"};eq(A.SetQuests.Offer(s,data),nil)
        s.skipped={};s.regionTarget={map=1};eq(A.SetQuests.Offer(s,data),nil)
    end)
    test("黑龙开门保留阵营与并行试炼，已接后段可从中途继续",function()
        local s=state("Horde")
        local h=G.Find("onyxia-h",s.faction)
        eq(G.Find("onyxia-a",s.faction),nil)
        eq(G.Progress(h,s).next.id,98325)
        s.quests[6584]={title="试炼",ready=true}
        local p=G.Progress(h,s)
        eq(p.next.id,6584);eq(p.status,"可交付")
        for _,row in ipairs(p.rows) do
            if row.id==6582 or row.id==6583 then assert(not row.future) end
            if row.id==6585 then assert(row.future) end
        end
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
