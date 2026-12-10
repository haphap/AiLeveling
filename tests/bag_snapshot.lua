return function(test,eq)
local names={"Constants","NUM_BAG_SLOTS","NUM_REAGENTBAG_SLOTS","KEYRING_CONTAINER","C_ActionBar","GetKeyRingSize","GetCVarBool","C_Container","C_Item","GetInventoryItemDurability"}
local saved={};for _,name in ipairs(names) do saved[name]=_G[name] end
local function fixture()
    Constants={InventoryConstants={NumBagSlots=4,NumReagentBagSlots=2}}
    NUM_BAG_SLOTS=4;NUM_REAGENTBAG_SLOTS=0;KEYRING_CONTAINER=-2
    C_ActionBar={ShouldShowKeyring=function() return true end}
    GetCVarBool=function() error("visibility must not affect inventory") end
    GetKeyRingSize=function() return 2 end
    GetInventoryItemDurability=nil
    local containers={
        [0]={free=2,items={{itemID=100,stackCount=2}}},
        [1]={free=3,family=0,items={}},[2]={free=1,family=32,items={}},
        [3]={free=0,family=0,items={}},[4]={free=0,family=0,items={}},
        [5]={free=1,family=32,items={{itemID=100,stackCount=3}}},
        [6]={free=9,family=0,items={}},
        [-2]={free=10,family=0,items={{itemID=200,stackCount=1,isLocked=true}}}}
    C_Container={GetContainerNumFreeSlots=function(id)
        local c=assert(containers[id],"bank/unknown container read");return c.free,c.family
    end,GetContainerNumSlots=function(id) assert(id~=-2,"use native keyring size");return #containers[id].items end,
    GetContainerItemInfo=function(id,slot) return containers[id].items[slot] end,
    GetContainerItemQuestInfo=function(bag,slot)
        local item=containers[bag].items[slot]
        return {isQuestItem=item and (item.itemID==100 or item.itemID==200)}
    end}
    C_Item={GetItemInfo=function(id) return "item"..id,nil,1,nil,nil,nil,nil,20,nil,nil,0 end,
        GetItemFamily=function(id) return id==100 and 32 or 0 end}
    local B={requestedItems={},Data={requirements={startItems={[100]=true}}}}
    for _,path in ipairs({"State.lua","Planner/Supplies.lua","Planner/TaskQueue.lua","QuestAssist.lua"}) do assert(loadfile(path))("AiLeveling",B) end
    local function snapshot(quests)
        local s={quests=quests or {}};local key={};B.State:SnapshotBags(s,key);B.Supplies:Snapshot(s)
        table.sort(key);return s,table.concat(key,"|")
    end
    return B,containers,snapshot
end
test("专业包与隐藏钥匙链计数进入任务缺失判断且不读取银行",function()
    local B,c,snapshot=fixture();local s,key=snapshot()
    eq(s.bags[100],5);eq(s.bags[200],1);eq(#s.bagEntries,3);eq(s.freeSlots,5)
    eq(s.inventory.bags[6].family,nil);eq(s.inventory.bags[-2].family,nil)
    eq(s.bagEntries[3].key,"-2:1");eq(s.bagEntries[3].locked,true)
    local rows=B.QuestAssist.Requirements({requiredItems={[100]=5,[200]=1}},s)
    eq(rows[1].missing,0);eq(rows[2].missing,0)
    c[5].items[1].stackCount=2;local changed,nextKey=snapshot();eq(key,nextKey)
    eq(B.QuestAssist.Requirements({requiredItems={[100]=5}},changed)[1].missing,1)
    local plan={fallback={targetKind="item",targetId=100,need=5}}
    eq(B.TaskQueue.StockChanged(plan,s.bags,changed.bags),true)
    eq(B.TaskQueue.StockChanged(plan,{[100]=3},changed.bags),false)
    c[0].items={};c[5].items[1].stackCount=4
    local moved,movedKey=snapshot();eq(movedKey,nextKey);eq(moved.bags[100],4)
    c[0].items={{itemID=900,stackCount=1}};local loot,lootKey=snapshot();eq(lootKey,movedKey);eq(loot.bags[900],1)
    c[0].items[1].stackCount=5;loot,lootKey=snapshot();eq(lootKey,movedKey);eq(loot.bags[900],5)
    B.Data.requirements.pickupItems={[215815]={[1]=true}}
    c[0].items[1]={itemID=215815,stackCount=1};local _,bookKey=snapshot();assert(bookKey~=movedKey)
    c[0].items[1].stackCount=2;local _,sameKey=snapshot();eq(sameKey,bookKey)
    c[0].items[1]={itemID=900,stackCount=5}
    c[0].items[2]={itemID=6948,stackCount=1};local hearth,hearthKey=snapshot();assert(hearthKey~=lootKey)
    eq(hearth.bags[6948],1)
end)

test("背包感叹号按任务编号加入指引并在接取或移除道具后消失",function()
    local _,bags,snapshot=fixture()
    local idle,oldKey=snapshot()
    local active=false
    C_Container.GetContainerItemQuestInfo=function(bag)
        return bag==0 and {questID=81768,isActive=active} or {isQuestItem=true}
    end
    local offered,newKey=snapshot();eq(offered.itemOffers[81768],100);assert(newKey~=oldKey)
    eq(next(idle.itemOffers),nil)
    active=true
    local accepted,acceptedKey=snapshot();eq(next(accepted.itemOffers),nil);eq(acceptedKey,oldKey)
    active=false;bags[0].items={}
    local removed,key=snapshot();eq(next(removed.itemOffers),nil);eq(key,oldKey)
end)

test("玛拉顿中间物品只在对应任务已接时触发刷新",function()
    local B,c,snapshot=fixture()
    local real={}
    assert(loadfile("Data/Questie.lua"))("AiLeveling",real)
    B.Data.DungeonStepItem=real.Data.DungeonStepItem
    for _,pair in ipairs({{7067,17764},{7041,17696},{7029,17696}}) do
        c[0].items[2]=nil
        local _,before=snapshot()
        c[0].items[2]={itemID=pair[2],stackCount=1}
        local _,idle=snapshot();eq(idle,before)
        local _,held=snapshot({[pair[1]]={}});assert(held~=before)
    end
end)

test("缺少额外容器能力时兼容标准包并保留空容器",function()
    local B,c,snapshot=fixture();Constants=nil;C_ActionBar=nil
    local s=snapshot();eq(s.bags[100],2);eq(s.bags[200],nil);eq(s.inventory.bags[5],nil)
    NUM_REAGENTBAG_SLOTS=2;s=snapshot();eq(s.bags[100],5)
    C_ActionBar={ShouldShowKeyring=function() return false end};s=snapshot();eq(s.inventory.bags[-2],nil)
    C_ActionBar.ShouldShowKeyring=function() return true end
    c[-2].items={};s=snapshot();eq(s.inventory.bags[-2].free,10);eq(s.bags[200],nil)
end)
for _,name in ipairs(names) do _G[name]=saved[name] end
end
