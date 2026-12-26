local ffi=require("ffi")
local jpeg=require("ffi/jpeg")
local clock=ffi.new("struct timespec[1]")
local function now()
    assert(ffi.C.clock_gettime(1,clock)==0)
    return tonumber(clock[0].tv_sec)*1000000+math.floor(tonumber(clock[0].tv_nsec)/1000)
end
return function(ui)
    local items,cache,order={},{},{}
    local file=assert(io.open("covers.bin","rb"))
    for line in io.lines("books.tsv") do
        local offset,len,title,author=line:match("^(%d+)\t(%d+)\t([^\t]+)\t(.+)$")
        items[#items+1]={tonumber(offset),tonumber(len),title,author}
    end
    assert(#items==252)
    local page=0
    return function(x,y)
        if not x then
            ui.canvas:fill(ui.bg)
            ui.header("Cover pressure")
            ui.button("Previous",200,1584,false,40)
            ui.button("Home",636,1584,false,40)
            ui.button("Next",1072,1584,false,40)
        elseif ui.hit(x,y,1072,1584,144) then page=page+1
        elseif ui.hit(x,y,200,1584,144) then page=page-1
        elseif ui.hit(x,y,636,1584,144) then page=0
        else error("unexpected tap") end
        local t,decoded,evicted=now(),0,0
        for i=page*9+1,page*9+9 do
            if cache[i] then
                for k,v in ipairs(order) do if v==i then table.remove(order,k); break end end
            else
                if #order==18 then
                    local old=table.remove(order,1)
                    cache[old]:free()
                    cache[old]=nil
                    evicted=evicted+1
                end
                local item=items[i]
                assert(file:seek("set",item[1]))
                cache[i]=jpeg.openDocumentFromMem(assert(file:read(item[2])),false)
                decoded=decoded+1
            end
            order[#order+1]=i
        end
        print(string.format("load page=%d decoded=%d evicted=%d us=%d",page,decoded,evicted,now()-t))
        ui.canvas:paintRect(40,272,1192,1216,ui.bg)
        for cell=0,8 do
            local i=page*9+cell+1
            local cx,top=231+405*(cell%3),272+413*math.floor(cell/3)
            local image=cache[i]:scale(208,277)
            ui.canvas:blitFrom(image,cx-104,top,0,0,208,277)
            image:free()
            ui.text(i..". "..items[i][3],40,cx,top+313,true)
            ui.text(items[i][4],36,cx,top+359,true)
        end
        if not x then return 0,0,1272,1696 end
        return 40,272,1192,1216
    end
end
