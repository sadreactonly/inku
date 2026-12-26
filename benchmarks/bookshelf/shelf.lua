-- The same 12 synthetic 96x128 grayscale covers as packages/ink_ui/example/bookshelf_data.dart.
local BB=require("ffi/blitbuffer")
local books={
 {"North Light","M. Vale"},{"The Crossing","O. Park"},{"After Rain","I. Stone"},
 {"Night Ferry","A. Reed"},{"Field Notes","S. Rowan"},{"Low Tide","J. Birch"},
 {"Still Water","K. Moss"},{"The Island","D. Lake"},{"East Wind","N. Hill"},
 {"Blue Hour","T. Page"},{"Sea Glass","B. Cole"},{"Wild Coast","G. Dale"},
}
local covers={}
local source=io.open("books.tsv","r")
if source then
    books={}
    local data=assert(io.open("covers.y8","rb"))
    for line in source:lines() do
        local title,author=line:match("^([^\t]+)\t(.+)$")
        assert(title and author)
        local image=BB.new(144,192,BB.TYPE_BB8)
        local pixels=assert(data:read(144*192))
        assert(#pixels==144*192)
        require("ffi").copy(image.data,pixels,#pixels)
        covers[#books]=image
        books[#books+1]={title,author}
    end
    source:close()
    data:close()
    assert(#books>=2)
end
local function cover(i)
    if covers[i] then return covers[i] end
    local image=BB.new(96,128,BB.TYPE_BB8)
    for y=0,127 do
        for x=0,95 do
            local dx,dy=x-25-i*13%48,y-32-i*7%24
            local gray=216-i%4*32
            if dx*dx+dy*dy<324 then gray=255 end
            if y>55+math.floor(math.abs(x-20-i*19%60)/2) then gray=72 end
            if y>108-math.floor((x+i*7)%120/3) then gray=24 end
            if y>112 and y%4==0 then gray=128 end
            image:setPixel(x,y,BB.Color8(gray))
        end
    end
    covers[i]=image
    return image
end

return function(ui)
    local offset=0
    local last=335*413-24-1216
    return function(x,y)
        if not x then
            ui.canvas:fill(ui.bg)
            ui.header("Bookshelf")
            ui.button("Previous",200,1584,false,48)
            ui.button("Jump",636,1584,false,48)
            ui.button("Next",1072,1584,false,48)
        elseif ui.hit(x,y,1072,1584,144) then offset=math.min(last,offset+1239)
        elseif ui.hit(x,y,200,1584,144) then offset=math.max(0,offset-1239)
        elseif ui.hit(x,y,636,1584,144) then
            offset=offset==0 and 55*1239 or offset==last and 0 or last
        else error("Unexpected tap") end
        ui.canvas:paintRect(40,272,1192,1216,ui.bg)
        if offset==0 then
            ui.text("Continue reading",48,40,296,false)
            ui.text(books[1][1],40,40,372,false)
            ui.text(books[2][1],40,40,478,false)
            ui.text("Library · 1,000 books",48,40,612,false)
        end
        for row=math.max(0,math.floor(offset/413)-1),333 do
            local top=272+(row+1)*413-offset
            if top>=1488 then break end
            if top+389>272 then
                assert(top>=272 and top+389<=1488)
                for col=0,2 do
                    local i=row*3+col
                    if i>=1000 then break end
                    local j=i%#books
                    local cx=231+405*col
                    local image=cover(j):scale(208,277)
                    ui.canvas:blitFrom(image,cx-104,top,0,0,208,277)
                    image:free()
                    local title=(i+1)..". "..books[j+1][1]
                    ui.text(title,40,cx,top+313,true)
                    ui.text(books[j+1][2],36,cx,top+359,true,BB.Color8(96))
                end
            end
        end
        if not x then return 0,0,1272,1696 end
        return 40,272,1192,1216
    end
end
