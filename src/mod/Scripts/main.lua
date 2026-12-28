-- Three Courts 2.0 beta for Kingdoms Reborn, Windows Steam 21894337.
-- The stock faction handler remains responsible for model and simulation selection.
local prefix = "/Script/PrototypeCity.LobbyUI"
local courts = {
    { "Sogdians", "Trading Post and a caravan treasury" },
    { "Karelians", "Forester, timber and an Industry Wild Card" },
    { "Nanyue", "Food Wild Cards and a Sustainability Book" },
}
local function say(msg) print("[ThreeCourts] " .. tostring(msg) .. "\n") end
local function guarded(fn, ...)
    local ok, result = pcall(fn, ...)
    if not ok then say(result) end
    return ok
end
local function valid(obj) return obj ~= nil and obj:IsValid() end
local function gameVersion()
    local dir = IterateGameDirectories().Game.Binaries.Win64.__absolute_path
    local f = assert(io.open(dir.."/PrototypeCity-Win64-Shipping.exe", "rb"))
    local size = f:seek("end")
    f:seek("set",472)
    local stamp = f:read(4)
    f:close()
    return size == 103551488 and stamp == string.pack("<I4",1770815564)
end

-- FPlayerInfo is the lobby preview value on this version of ULobbyUI.
-- The two logo opacity fields encode a court without touching the logo or RGB values.
local function props()
    for _,p in ipairs({
        {"TCBackground", PropertyTypes.FloatProperty, 40+12},
        {"TCForeground", PropertyTypes.FloatProperty, 56+12},
        {"TCBase", PropertyTypes.IntProperty, 88},
    }) do
        RegisterCustomProperty({Name=p[1], Type=p[2], BelongsToClass=prefix, OffsetInternal=1184+p[3]})
    end
end
local function badge(ui)
    local a,b=ui.TCBackground,ui.TCForeground
    for n=1,3 do
        if a==1-n/4096 and (b==1-(8+n)/8192 or b==1-(16+n)/8192) then return n end
    end
    return 0
end
local function clear(ui)
    if badge(ui)~=0 then ui.TCBackground=1.0; ui.TCForeground=1.0 end
end
local active, panel, boxes, choosing, last = nil,nil,{},false,-1
local function paint(ui)
    local marked=badge(ui)
    if marked~=ui.TCBase then marked=0 end
    for i,box in ipairs(boxes) do
        if valid(box) then box:SetIsChecked(i==marked) end
    end
    last=marked
end
local function choose(ui,n)
    assert(valid(ui) and n>=1 and n<=3)
    assert(badge(ui)~=0 or (ui.TCBackground==1.0 and ui.TCForeground==1.0),
        "Choose standard logo colors first, then reselect the court.")
    choosing=true
    local ok,err=pcall(function()
        if n==1 then ui:OnClickChooseFaction2()
        elseif n==2 then ui:OnClickChooseFaction3()
        else ui:OnClickChooseFaction4() end
    end)
    choosing=false
    if not ok then error(err) end
    assert(ui.TCBase==n, "Unexpected lobby layout. Court selection cancelled.")
    ui.TCBackground=1-n/4096
    ui.TCForeground=1-(8+n)/8192
    assert(badge(ui)==n,"The lobby did not accept the badge.")
    paint(ui)
    say("Selected "..courts[n][1])
end
local function make(cls,outer)
    local class=StaticFindObject("/Script/UMG."..cls)
    assert(valid(class),cls.." unavailable")
    local obj=StaticConstructObject(class,outer)
    assert(valid(obj),"Could not construct "..cls)
    return obj
end
local function mount(ui)
    if not valid(ui) or not valid(ui.ChooseFactionWrapBox) then return end
    local wrap=ui.ChooseFactionWrapBox
    if valid(panel) and panel:GetAddress()==wrap:GetAddress() and #boxes==3 and valid(boxes[1]) then
        paint(ui)
        return
    end
    active=ui; panel=wrap; boxes={}; last=-1
    local outer=wrap:GetOuter()
    local row=make("HorizontalBox",outer)
    for n,entry in ipairs(courts) do
        local box=make("CheckBox",outer)
        local text=make("TextBlock",outer)
        text:SetText(FText(" "..(n+6).."  "..entry[1].."   "))
        guarded(function()
            local f=text.Font
            f.Size=16
            text:SetFont(f)
        end)
        text:SetVisibility(3) -- HitTestInvisible
        box:SetContent(text)
        box:SetToolTipText(FText(entry[2]..". Use Three Courts on the first save."))
        row:AddChild(box)
        boxes[n]=box
    end
    local slot=wrap:AddChild(row)
    assert(valid(slot),"Could not extend the faction wrap box.")
    guarded(function() slot:SetFillEmptySpace(true) end)
    paint(ui)
    say("Mounted slots 7, 8 and 9 in "..wrap:GetFullName())
end
local function tick()
    if not valid(active) or not valid(panel) or not panel:IsVisible() then return end
    if not valid(active.LobbyChooseLogoOverlay) or not active.LobbyChooseLogoOverlay:IsVisible() then return end
    if not active.ChooseFactionButton2:GetIsEnabled() then return end
    if #boxes~=3 then return end
    for n,box in ipairs(boxes) do
        if valid(box) and n~=last and box:IsChecked() then
            box:SetIsChecked(false)
            choose(active,n)
            return
        end
    end
    if last>0 and (badge(active)~=last or active.TCBase~=last or not boxes[last]:IsChecked()) then paint(active) end
end
-- The portrait's native list has a six-element callback. Keep that callback on
-- its own widget and expose the expanded choices through a sibling list instead.
local portrait, quick, original, qindex, hidden, holder
local function restoreQuick()
    if valid(quick) then quick:RemoveFromParent() end
    if valid(hidden) and valid(holder) and valid(original) then
        original:RemoveFromParent()
        hidden:RemoveFromParent()
        holder:AddChild(original)
    end
    quick=nil;hidden=nil;holder=nil
end
local function openLobby()
    -- A level change can leave an earlier lobby in the object list. The owning
    -- HUD points at the instance that currently receives the player's input.
    local best=nil
    for _,hud in ipairs(FindAllOf("PunLobbyHUD") or {}) do
        if valid(hud) and valid(hud._lobbyUI) and hud._lobbyUI:IsInViewport() then
            local ui=hud._lobbyUI
            if valid(ui.ChooseFactionWrapBox) then best=ui end
        end
    end
    if best then return best end
    for _,ui in ipairs(FindAllOf("LobbyUIWidget_C") or {}) do
        if valid(ui) and ui:IsInViewport() and valid(ui.ChooseFactionWrapBox) then
            best=ui
        end
    end
    return best
end
local function mapOption(ui)
    local native=original:GetSelectedIndex()
    if native<0 or native>5 then return nil end
    local n=badge(ui)
    if n>0 and n==native and n==ui.TCBase then return n+5 end
    return native
end
local function align(ui)
    if valid(quick) then
        local pos=mapOption(ui)
        if pos and pos~=qindex then quick:SetSelectedIndex(pos);qindex=pos end
    end
end
local function attachQuick(ui)
    local player=ui.SinglePlayerPortraitUI
    if not valid(player) or not valid(ui.SinglePlayerPortraitUIOuter) or not ui.SinglePlayerPortraitUIOuter:IsVisible() then return end
    local dd=player.FactionSelectionDropdown
    if not valid(dd) or dd:GetOptionCount()~=6 or dd:GetSelectedIndex()<0 or not dd:IsVisible() or not dd:GetIsEnabled() then return end
    if valid(quick) and valid(original) and dd:GetAddress()==original:GetAddress() then return end
    local host=dd:GetParent()
    if not valid(host) then return end
    local q=make("ComboBoxString",dd:GetOuter())
    for _,name in ipairs({"WidgetStyle","ItemStyle","ContentPadding","Font","ForegroundColor","MaxListHeight"}) do
        q[name]=dd[name]
    end
    for i=0,5 do q:AddOption(dd:GetOptionAtIndex(i):ToString()) end
    for _,e in ipairs(courts) do q:AddOption(e[1]) end
    assert(q:GetOptionCount()==9,"Could not populate expanded roster")
    local index=dd:GetSelectedIndex()
    local n=badge(ui)
    if n>0 and n==index then index=n+5 end
    q:SetSelectedIndex(index)
    q:SetToolTipText(FText("Three Courts  |  Original factions and three alternate founding charters"))
    local shell=make("SizeBox",dd:GetOuter())
    shell:SetVisibility(1)
    local child=host:AddChild(q)
    assert(valid(child),"No portrait slot")
    guarded(function() child:SetHorizontalAlignment(2) end)
    -- The game sets the native list visible every frame. Collapsing only its
    -- container keeps the native callback and list alive without a second menu.
    if not valid(host:AddChild(shell)) then q:RemoveFromParent();return end
    quick=q;original=dd;portrait=player;qindex=index;active=ui
    hidden=shell;holder=host
    dd:RemoveFromParent()
    if not valid(shell:SetContent(dd)) then restoreQuick();return end
    say("Portrait list ready with "..q:GetOptionCount().." factions on "..ui:GetFName():ToString())
end
local function quickTick(ui)
    if not valid(quick) or not valid(original) or not valid(portrait) then return end
    if not ui.SinglePlayerPortraitUIOuter:IsVisible() then return end
    if not original:IsVisible() then quick:SetVisibility(1);return end
    if not quick:IsVisible() then quick:SetVisibility(0) end
    if ui.LobbyChooseLogoOverlay:IsVisible() then return end
    if not original:GetIsEnabled() then quick:SetIsEnabled(false);return end
    if not quick:GetIsEnabled() then quick:SetIsEnabled(true) end
    local index=quick:GetSelectedIndex()
    if index~=qindex and index>=0 and index<9 then
        local old=qindex
        qindex=index
        local ok,err=pcall(function()
            portrait:OnClickPlayerLogoChangeButton()
            assert(ui.LobbyChooseLogoOverlay:IsVisible(),"Open Edit to choose a court.")
            if index>=6 then
                choose(ui,index-5)
            else
                clear(ui)
                local fn="OnClickChooseFaction"..(index+1)
                ui[fn](ui)
            end
            ui:OnClickChoosePlayerLogoCloseButton()
        end)
        if not ok then quick:SetSelectedIndex(old);qindex=old;error(err) end
        say("Portrait selection confirmed "..index)
    elseif not quick:IsOpen() then align(ui) end
end


local function start()
    assert(gameVersion(),"Unsupported build. Lobby controls are disabled.")
    props()
    local function bind(name,post)
        RegisterHook(prefix..":"..name,function() end,function(self)
            guarded(function() post(self:get()) end)
        end)
    end
    for _,name in ipairs({"OnVisibleLobbyChooseLogoOverlay","OnClickChooseFactionSectionButton"}) do
        bind(name,mount)
    end
    for _,suffix in ipairs({"1","2","3","4","5","6","_Coop"}) do
        bind("OnClickChooseFaction"..suffix,function(ui)
            if not choosing then
                clear(ui)
                if valid(active) and ui:GetAddress()==active:GetAddress() then paint(ui) end
            end
        end)
    end
    -- The logo panel can also be opened by native code without the reflected event.
    local function discover()
        local ui=openLobby()
        if valid(ui) then
            guarded(attachQuick,ui)
            if valid(quick) and (not valid(active) or not active:IsInViewport()) then active=ui end
        end
        if valid(ui) and valid(ui.ChooseFactionWrapBox) and valid(ui.LobbyChooseLogoOverlay)
            and ui.LobbyChooseLogoOverlay:IsVisible() and (not valid(active) or not valid(panel) or active:GetAddress()~=ui:GetAddress()) then
            mount(ui)
        end
    end
    LoopInGameThreadWithDelay(800,function() guarded(discover) end)
    LoopInGameThreadWithDelay(60,function()
        if valid(active) and valid(quick) and not guarded(quickTick,active) then
            guarded(restoreQuick)
        end
        if active and not guarded(tick) then active=nil; panel=nil; boxes={} end
    end)
    for n,key in ipairs({Key.SEVEN,Key.EIGHT,Key.NINE}) do
        RegisterKeyBind(key,function()
            ExecuteInGameThread(function()
                guarded(function()
                    if valid(active) and valid(panel) and panel:IsVisible() and active.LobbyChooseLogoOverlay:IsVisible()
                        and active.ChooseFactionButton2:GetIsEnabled() then choose(active,n) end
                end)
            end)
        end)
    end
    say("Ready. Open faction selection in a new lobby.")
end
ExecuteInGameThread(function() guarded(start) end)

