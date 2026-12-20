-- Dumps the geometry of a mock frame tree for tools/preview_layout.py.
-- Usage (after building UI on the mock): DumpLayout(rootFrame, "out.txt")
local function rectOf(f,cache)
    if cache[f] then return cache[f] end
    local p=f.parent
    local pr
    if p and p~=UIParent then pr=rectOf(p,cache) else pr={0,0,f.w or 0,f.h or 0} end -- root: origin
    local x,y,w,h=pr[1],pr[2],f.w or 0,f.h or 0
    local pts=f.points or {}
    local function rel(point,rel,rp,ox,oy)
        local r=pr
        if type(rel)=="table" and rel~=p and rel~=UIParent then r=rectOf(rel,cache) end
        rp=rp or point; ox=ox or 0; oy=oy or 0
        local ax=r[1]+(rp:find("LEFT") and 0 or rp:find("RIGHT") and r[3] or r[3]/2)
        local ay=r[2]+(rp:find("TOP") and 0 or rp:find("BOTTOM") and r[4] or r[4]/2)
        return ax+ox,ay-oy
    end
    local function norm(pt)
        local point,a,b,c,d=pt[1],pt[2],pt[3],pt[4],pt[5]
        if type(a)=="number" then return point,nil,point,a,b end
        if a==nil then return point,nil,point,0,0 end
        if type(b)=="number" then return point,a,point,b,c end
        return point,a,b,c,d
    end
    if pts[1] and pts[1][1]=="ALL" then
        local r=pts[1][2] and pts[1][2]~=p and rectOf(pts[1][2],cache) or pr
        x,y,w,h=r[1],r[2],r[3],r[4]
    elseif #pts>=2 then
        local p1,r1,rp1,ox1,oy1=norm(pts[1]); local p2,r2,rp2,ox2,oy2=norm(pts[2])
        local x1,y1=rel(p1,r1,rp1,ox1,oy1); local x2,y2=rel(p2,r2,rp2,ox2,oy2)
        if p1:find("LEFT") and p2:find("RIGHT") then x=x1; w=x2-x1 end
        if p1:find("TOP") and p2:find("BOTTOM") then y=y1; h=y2-y1 else y=y1-(p1:find("TOP") and 0 or p1:find("BOTTOM") and h or h/2) end
        if not (p1:find("LEFT") and p2:find("RIGHT")) then x=x1-(p1:find("LEFT") and 0 or p1:find("RIGHT") and w or w/2) end
    elseif #pts==1 then
        local point,r,rp,ox,oy=norm(pts[1])
        local ax,ay=rel(point,r,rp,ox,oy)
        x=ax-(point:find("LEFT") and 0 or point:find("RIGHT") and w or w/2)
        y=ay-(point:find("TOP") and 0 or point:find("BOTTOM") and h or h/2)
    else
        x,y=pr[1],pr[2]; if f.kind=="Texture" and w==0 then w,h=pr[3],pr[4] end
    end
    local s=f.scale or 1
    if s~=1 and f.parent and f.parent~=UIParent then
        -- children of a scaled frame: approximate by scaling size and offset from the parent
        w,h=w*s,h*s; x=pr[1]+(x-pr[1])*s; y=pr[2]+(y-pr[2])*s
    end
    cache[f]={x,y,w,h}
    return cache[f]
end
local function visible(f,root)
    local p=f
    while p and p~=root do if not p.shown then return false end; p=p.parent end
    return f.shown~=false
end
local function q(v) return (tostring(v):gsub("[\t\n]"," ")) end
function DumpLayout(root,path)
    local out=assert(io.open(path,"w"))
    local cache={}
    local function walk(f,depth)
        if not visible(f,root) then return end
        local r=rectOf(f,cache)
        local a=f.alpha or 1
        if f.backdrop then
            local bc=f.backdropColor or {1,1,1,1}; local ec=f.borderColor or {0,0,0,0}
            out:write(table.concat({"B",depth,r[1],r[2],r[3],r[4],q(f.backdrop.bgFile or ""),bc[1],bc[2],bc[3],bc[4] or 1,ec[1],ec[2],ec[3],ec[4] or 1,a},"\t"),"\n")
        end
        for _,t in ipairs(f.regions) do
            if visible(t,root) and t.kind=="Texture" then
                local tr=rectOf(t,cache)
                local c=t.colorTexture or t.vertex or {1,1,1,1}
                local tc=t.texCoord or {0,1,0,1}
                out:write(table.concat({"T",depth,tr[1],tr[2],tr[3],tr[4],q(t.texture or ""),c[1],c[2],c[3],c[4] or 1,t.colorTexture and 1 or 0,(t.alpha or 1)*a,tc[1],tc[2],tc[3],tc[4]},"\t"),"\n")
            end
        end
        if f.kind=="StatusBar" and f.barTexture then
            local mn,mx=f.min or 0,f.max or 1; local v=f.value or 0
            local frac=mx>mn and (v-mn)/(mx-mn) or 0
            local c=f.barColor or {1,1,1,1}
            out:write(table.concat({"S",depth,r[1],r[2],r[3],r[4],q(f.barTexture.texture or ""),c[1],c[2],c[3],c[4] or 1,frac,a},"\t"),"\n")
        end
        for _,t in ipairs(f.regions) do
            if visible(t,root) and t.kind=="FontString" and t.text and t.text~="" then
                local tr=rectOf(t,cache)
                local c=t.color or {1,1,1,1}; local font=t.font or {"",12,""}
                out:write(table.concat({"F",depth,tr[1],tr[2],tr[3],tr[4],q(t.text),c[1],c[2],c[3],c[4] or 1,font[2],q(t.justify or "LEFT"),(t.alpha or 1)*a,(t.points and t.points[1] and t.points[1][1]) or "TOPLEFT"},"\t"),"\n")
            end
        end
        for _,c in ipairs(f.children) do walk(c,depth+1) end
    end
    walk(root,0)
    out:close()
end
