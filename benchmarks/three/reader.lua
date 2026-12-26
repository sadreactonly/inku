return function(ui)
    local file=assert(io.open("book.json","rb"))
    local editions=assert(require("dkjson").decode(file:read("*a")))[2]
    file:close()
    local large,dark,mark,index=false,false,nil,1
    local pages=editions[1]
    local function locate(target)
        for i=#pages,1,-1 do
            if pages[i][1]==target[1] and pages[i][2]<=target[2] then return i end
        end
        error("Invalid reading position")
    end
    local function marked() return mark and locate(mark)==index end
    local function markButton()
        ui.button(marked() and "Unmark" or "Mark",636,1432,marked())
    end
    return function(x,y)
        local full=not x
        if x then
            if ui.hit(x,y,244,1432,144) and index>1 then index=index-1
            elseif ui.hit(x,y,1028,1432,144) and index<#pages then index=index+1
            elseif ui.hit(x,y,636,1432,144) then
                if marked() then mark=nil else mark=pages[index] end
                markButton()
                return 476,1360,320,144
            elseif ui.hit(x,y,244,1592,144) then
                local chapter=pages[index][1]
                repeat index=index+1 until index>#pages or pages[index][1]>chapter
                if index>#pages then index=1 end
            elseif ui.hit(x,y,636,1592,144) then
                local current=pages[index]
                large=not large
                pages=editions[large and 2 or 1]
                index=locate(current)
                full=true
            elseif ui.hit(x,y,1028,1592,144) then
                dark=not dark
                full=true
            else return end
        end
        ui.theme(dark)
        if full then
            ui.canvas:fill(ui.bg)
            ui.button("Back",244,1432)
            ui.button("Next",1028,1432)
            ui.button("Chapter",244,1592)
            ui.button(large and "A -" or "A +",636,1592)
            ui.button(dark and "Light" or "Dark",1028,1592)
        end
        ui.header(string.format("Alice   /   Ch. %d     %d of %d",pages[index][1],index,#pages))
        ui.canvas:paintRect(64,256,1144,1096,ui.bg)
        local height=large and 72 or 60
        for i,line in ipairs(pages[index][3]) do
            local right=ui.text(line,large and 50 or 42,64,256+(i-0.5)*height,false)
            assert(right<=1208,"Line overflows page")
        end
        if full or mark then
            markButton()
            return 0,0,1272,1696
        end
        return 64,42,1144,1310
    end
end
