-- A small, permissive WoW API stand-in for Quiet Blue's offline checks (plain Lua 5.1).
-- Unknown widget methods are no-ops, so this proves load order, logic and state handling,
-- never how anything looks in the client.
MOCK={frames={},time=1000,combat=false,timers={},messages={},cursor={0,0},focus=nil,units={}}
local noop=function() end
local methods={}
-- Missing widget methods (verb-named keys) are no-ops; other missing keys stay nil, so
-- optional regions like f.NineSlice read as absent.
local VERBS={"Set","Get","Is","Has","Enable","Disable","Register","Unregister","Clear","Create","Add","Remove","Start","Stop","Play","Lock","Unlock","Raise","Lower","Can","Adjust","Update","Apply","Reset"}
local meta={__index=function(t,k)
    local m=methods[k]; if m then return m end
    if type(k)=="string" then for _,v in ipairs(VERBS) do if k:sub(1,#v)==v and k:sub(#v+1,#v+1):match("%u") then return noop end end end
end}
local function make(kind,name,parent)
    local f=setmetatable({kind=kind,name=name,parent=parent,scripts={},shown=true,alpha=1,w=0,h=0,children={},regions={},hooks={}},meta)
    MOCK.frames[#MOCK.frames+1]=f
    if parent and parent.children then
        if kind=="Texture" or kind=="FontString" or kind=="MaskTexture" then parent.regions[#parent.regions+1]=f
        else parent.children[#parent.children+1]=f end
    end
    if name then _G[name]=f end
    return f
end
MOCK.make=make
function CreateFrame(kind,name,parent,template) local f=make(kind,name,parent or UIParent); f.template=template; return f end
function methods:CreateTexture(name) return make("Texture",name,self) end
function methods:CreateFontString(name) return make("FontString",name,self) end
function methods:CreateMaskTexture(name) return make("MaskTexture",name,self) end
function methods:CreateAnimationGroup()
    local g=make("AnimationGroup",nil,nil); g.playing=false
    function g:CreateAnimation() return make("Animation",nil,nil) end
    function g:Play() self.playing=true end
    function g:Stop() self.playing=false end
    function g:IsPlaying() return self.playing end
    return g
end
function methods:GetObjectType() return self.kind end
function methods:GetName() return self.name end
function methods:SetParent(p)
    if self.parent and self.parent.children then
        for i,c in ipairs(self.parent.children) do if c==self then table.remove(self.parent.children,i) break end end
    end
    self.parent=p
    if p and p.children and self.kind~="Texture" and self.kind~="FontString" then p.children[#p.children+1]=self end
end
function methods:GetParent() return self.parent end
function methods:GetChildren() return unpack(self.children) end
function methods:GetNumChildren() return #self.children end
function methods:GetRegions() return unpack(self.regions) end
function methods:Show() self.shown=true; if self.scripts.OnShow then self.scripts.OnShow(self) end end
function methods:Hide() self.shown=false; if self.scripts.OnHide then self.scripts.OnHide(self) end end
function methods:SetShown(v) if v then self:Show() else self:Hide() end end
function methods:IsShown() return self.shown end
function methods:IsVisible()
    local f=self
    while f do if not f.shown then return false end; f=f.parent end
    return true
end
function methods:SetAlpha(a)
    self.alpha=a
    for _,fn in ipairs(self.hooks.SetAlpha or {}) do fn(self,a) end
end
function methods:GetAlpha() return self.alpha end
function methods:SetSize(w,h) self.w=w; self.h=h end
function methods:SetWidth(w) self.w=w end
function methods:SetHeight(h) self.h=h end
function methods:GetWidth() return self.w end
function methods:GetHeight() return self.h end
function methods:GetSize() return self.w,self.h end
function methods:SetPoint(...) self.points=self.points or {}; self.points[#self.points+1]={...} end
function methods:ClearAllPoints() self.points={} end
function methods:GetNumPoints() return #(self.points or {}) end
function methods:GetPoint(i) return unpack((self.points or {})[i or 1] or {}) end
function methods:SetAllPoints(t) self.points={{"ALL",t}} end
-- Geometry for hover checks: tests give a frame rect={l,r,b,t}.
function methods:GetLeft() return self.rect and self.rect[1] end
function methods:GetRight() return self.rect and self.rect[2] end
function methods:GetBottom() return self.rect and self.rect[3] end
function methods:GetTop() return self.rect and self.rect[4] end
function methods:GetCenter() if self.rect then return (self.rect[1]+self.rect[2])/2,(self.rect[3]+self.rect[4])/2 end return 0,0 end
function methods:GetEffectiveScale() return 1 end
function methods:SetScale(s) self.scale=s end
function methods:GetScale() return self.scale or 1 end
function methods:SetFrameLevel(l) self.level=l end
function methods:GetFrameLevel() return self.level or 1 end
function methods:SetFrameStrata(s) self.strata=s end
function methods:GetFrameStrata() return self.strata or "MEDIUM" end
function methods:SetScript(k,v) self.scripts[k]=v end
function methods:GetScript(k) return self.scripts[k] end
function methods:HookScript(k,fn)
    local old=self.scripts[k]
    self.scripts[k]=function(...) if old then old(...) end; return fn(...) end
end
function methods:RegisterEvent(e) self.events=self.events or {}; self.events[e]=true end
function methods:RegisterUnitEvent(e) self.events=self.events or {}; self.events[e]=true end
function methods:UnregisterEvent(e) if self.events then self.events[e]=nil end end
function methods:UnregisterAllEvents() self.events={} end
function methods:SetText(s) self.text=s~=nil and tostring(s) or "" end
function methods:SetFormattedText(fmt,...) self.text=string.format(fmt,...) end
function methods:GetText() return self.text end
function methods:SetFont(file,size,flags) self.font={file,size,flags} end
function methods:GetFont() return unpack(self.font or {"Fonts\\FRIZQT__.TTF",12,""}) end
function methods:SetTextColor(r,g,b,a) self.color={r,g,b,a} end
function methods:GetTextColor() return unpack(self.color or {1,1,1,1}) end
function methods:SetTexture(t) self.texture=t; return true end
function methods:GetTexture() return self.texture end
function methods:SetColorTexture(r,g,b,a) self.texture="color"; self.colorTexture={r,g,b,a} end
function methods:SetVertexColor(r,g,b,a) self.vertex={r,g,b,a} end
function methods:SetBackdrop(b) self.backdrop=b end
function methods:SetJustifyH(j) self.justify=j end
function methods:SetBackdropColor(r,g,b,a) self.backdropColor={r,g,b,a} end
function methods:SetBackdropBorderColor(r,g,b,a) self.borderColor={r,g,b,a} end
function methods:SetMinMaxValues(a,b) self.min,self.max=a,b end
function methods:GetMinMaxValues() return self.min or 0,self.max or 1 end
function methods:SetValue(v) self.value=v end
function methods:GetValue() return self.value end
function methods:SetStatusBarTexture(t)
    self.barTexture=self.barTexture or make("Texture",nil,self)
    self.barTexture.texture=t
end
function methods:GetStatusBarTexture() self.barTexture=self.barTexture or make("Texture",nil,self); return self.barTexture end
function methods:SetStatusBarColor(r,g,b,a) self.barColor={r,g,b,a} end
function methods:IsMouseClickEnabled() return self.mouseClick~=false end
function methods:SetMouseClickEnabled(v) self.mouseClick=v end
function methods:IsMouseWheelEnabled() return self.mouseWheel==true end
function methods:EnableMouseWheel(v) self.mouseWheel=v end
function methods:EnableMouse(v) self.mouse=v end
function methods:IsMouseEnabled() return self.mouse==true end
function methods:SetIgnoreParentAlpha(v) self.ignoreAlpha=v end
function methods:IsIgnoringParentAlpha() return self.ignoreAlpha end
function methods:SetDesaturated(v) self.desaturated=v end
function methods:AddMessage(s) MOCK.messages[#MOCK.messages+1]=s end
function methods:HasFocus() return self.hasFocus==true end
function methods:IsProtected() return self.protected==true end
function methods:IsForbidden() return false end
function methods:SetSnapToPixelGrid() end
function methods:SetTexelSnappingBias() end

function hooksecurefunc(obj,name,fn)
    if type(obj)=="string" then
        local orig=_G[obj]; _G[obj]=function(...) local r={orig(...)}; fn(...); return unpack(r) end
        return
    end
    obj.hooks[name]=obj.hooks[name] or {}
    table.insert(obj.hooks[name],fn)
end

-- Clock, timers, combat, events -----------------------------------------------------
function GetTime() return MOCK.time end
C_Timer={After=function(d,fn) MOCK.timers[#MOCK.timers+1]={MOCK.time+d,fn} end}
function MOCK.advance(dt,step)
    step=step or .05
    local t=0
    while t<dt-1e-9 do
        MOCK.time=MOCK.time+step; t=t+step
        local due={}
        for i=#MOCK.timers,1,-1 do if MOCK.timers[i][1]<=MOCK.time then due[#due+1]=MOCK.timers[i][2]; table.remove(MOCK.timers,i) end end
        for _,fn in ipairs(due) do fn() end
        for _,f in ipairs(MOCK.frames) do if f.scripts.OnUpdate then f.scripts.OnUpdate(f,step) end end
    end
end
function MOCK.fire(event,...)
    for _,f in ipairs(MOCK.frames) do
        if f.events and f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f,event,...) end
    end
end
function InCombatLockdown() return MOCK.combat end
function GetCursorPosition() return MOCK.cursor[1],MOCK.cursor[2] end
function GetMouseFoci() return {MOCK.focus or WorldFrame} end
function issecretvalue() return false end

-- Units ------------------------------------------------------------------------------
MOCK.units.player={name="Ашот",level=17,health=730,healthMax=1000,power=460,powerMax=1000,powerType="MANA",guid="P-1"}
MOCK.units.target={name="Кобольд",level=18,health=300,healthMax=600,power=0,powerMax=0,powerType="RAGE",guid="C-2"}
local function U(u) return MOCK.units[u] end
function UnitExists(u) return U(u)~=nil end
function UnitName(u) return U(u) and U(u).name end
function UnitLevel(u) return U(u) and U(u).level or 0 end
function UnitHealth(u) return U(u) and U(u).health or 0 end
function UnitHealthMax(u) return U(u) and U(u).healthMax or 0 end
function UnitPower(u) return U(u) and U(u).power or 0 end
function UnitPowerMax(u) return U(u) and U(u).powerMax or 0 end
function UnitPowerType(u) local x=U(u); return 0,x and x.powerType or "MANA" end
function UnitGUID(u) return U(u) and U(u).guid end
function UnitIsDeadOrGhost() return false end
function UnitIsGhost() return false end
function UnitIsConnected() return true end
function UnitClass() return "Жрец","PRIEST" end
function SetPortraitTexture(t,u) t.portraitOf=u end
function GetCreatureDifficultyColor() return {r=1,g=.82,b=0} end

-- World ----------------------------------------------------------------------------
STANDARD_TEXT_FONT="Fonts\\FRIZQT__.TTF"
UIParent=make("Frame","UIParent",nil); UIParent:SetSize(1920,1080)
WorldFrame=make("Frame","WorldFrame",nil)
Minimap=make("Frame","Minimap",UIParent); Minimap:SetSize(140,140)
DEFAULT_CHAT_FRAME=make("Frame","DEFAULT_CHAT_FRAME",UIParent)
GameTooltip=make("Frame","GameTooltip",UIParent)
UISpecialFrames={}; SlashCmdList={}
for _,n in ipairs({"PlayerFrame","TargetFrame","PetFrame","FocusFrame"}) do local f=make("Button",n,UIParent); f:SetSize(232,100); f.protected=true end
PartyMemberFrame1=make("Button","PartyMemberFrame1",UIParent); PartyMemberFrame1.protected=true
Enum={}

-- WordLens additions ----------------------------------------------------------------
MOCK.locale="ruRU"; MOCK.keys={alt=false,ctrl=false,shift=false}
function GetLocale() return MOCK.locale end
function IsAltKeyDown() return MOCK.keys.alt end
function IsControlKeyDown() return MOCK.keys.ctrl end
function IsShiftKeyDown() return MOCK.keys.shift end
function strsplit(sep,s)
    local out={}
    for f in (s..sep):gmatch("(.-)"..sep) do out[#out+1]=f end
    return unpack(out)
end
function tinsert(t,v) t[#t+1]=v end
time=os.time
-- Text metrics: 0.5 em per character (UTF-8 aware), lines at 1.2 em.
local function chars(s) local _,n=s:gsub("[^\128-\191]",""); return n end
function methods:GetStringWidth() return chars(self.text or "")*((self.font and self.font[2]) or 12)*.5 end
function methods:GetStringHeight() local _,n=(self.text or ""):gsub("\n",""); return (n+1)*((self.font and self.font[2]) or 12)*1.2 end
function methods:GetJustifyH() return self.justify or "LEFT" end
function methods:IsObjectType(k) return self.kind==k end
function methods:IsMouseOver() return self.mouseOver==true end
function methods:NumLines() return self.lines or 0 end
function wipe(t) for k in pairs(t) do t[k]=nil end return t end
date=os.date
function EnumerateFrames(prev)
    local found=prev==nil
    for _,f in ipairs(MOCK.frames) do
        if found and f.kind~="Texture" and f.kind~="FontString" and f.kind~="MaskTexture" and f.kind~="AnimationGroup" and f.kind~="Animation" then return f end
        if f==prev then found=true end
    end
end
function methods:GetObjectType() return self.kind end
function methods:GetNumRegions() return #self.regions end
function methods:SetTexCoord(a,b,c,d) self.texCoord={a,b,c,d} end
function methods:GetEffectiveAlpha() return self.alpha or 1 end
