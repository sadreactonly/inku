require("setupkoenv")
local ffi = require("ffi")
local BB = require("ffi/blitbuffer")
local FT = require("ffi/freetype")
assert(jit.status() and BB.has_cblitbuffer, "LuaJIT and native BlitBuffer required")
print(jit.version, "native BlitBuffer", BB.has_cblitbuffer)
ffi.cdef[[
unsigned char *ink_start(void);
int ink_tap(void);
int ink_refresh(int x,int y,int w,int h);
void ink_close(void);
]]
local bridge = ffi.load("./libink.so")
local W, H = 1272, 1696
local ui = {black=BB.COLOR_BLACK, white=BB.COLOR_WHITE}
local fonts = {}

-- Only the glyphs are cached. Text is laid out and blitted on each repaint.
local function glyphs(size)
    if not fonts[size] then
        local face = FT.newFaceSize("assets/Roboto-Regular.ttf", size)
        fonts[size] = setmetatable({}, {__index=function(cache, char)
            local cp = char:byte()
            if #char == 2 then
                cp = (cp % 32) * 64 + char:byte(2) % 64
            else
                assert(#char == 1, "Unsupported character in Latin-1 benchmark")
            end
            local glyph = face:renderGlyph(cp)
            cache[char] = glyph
            return glyph
        end})
    end
    return fonts[size]
end

function ui.text(text, size, x, centerY, centered, color)
    local font = glyphs(size)
    local pattern = "[%z\1-\127\194-\244][\128-\191]*"
    if centered then
        local width = 0
        for char in text:gmatch(pattern) do width = width + font[char].ax end
        x = x - math.floor(width/2)
    end
    local baseline = centerY + math.floor(size * 0.34)
    for char in text:gmatch(pattern) do
        local g = font[char]
        if g.bb:getWidth() > 0 and g.bb:getHeight() > 0 then
            ui.canvas:colorblitFrom(g.bb, x+g.l, baseline-g.t, 0, 0, nil, nil, color or ui.fg)
        end
        x = x + g.ax
    end
    return x
end

function ui.theme(dark)
    ui.fg = dark and ui.white or ui.black
    ui.bg = dark and ui.black or ui.white
end

function ui.button(label, x, y, filled, size, height)
    height = height or 144
    ui.canvas:paintRect(x-160, y-height/2, 320, height, ui.fg)
    if not filled then
        ui.canvas:paintRect(x-155, y-height/2+5, 310, height-10, ui.bg)
    end
    ui.text(label, size or 38, x, y, true, filled and ui.bg or ui.fg)
end

function ui.header(title)
    ui.canvas:paintRect(0, 0, 880, 228, ui.bg)
    ui.text(title, 41, 64, 114, false)
    ui.button("Close",1048,114)
    ui.canvas:paintRect(64,228,1144,4,ui.fg)
end

function ui.hit(x,y,cx,cy,height)
    return x>=cx-160 and x<cx+160 and y>=cy-height/2 and y<cy+height/2
end

function ui.run(app)
    local pixels = bridge.ink_start()
    assert(pixels ~= nil, "Display unavailable")
    local original = ffi.new("uint8_t[?]", W*H)
    ffi.copy(original,pixels,W*H)
    local screen = BB.new(W,H,BB.TYPE_BB8,pixels,W)
    ui.canvas = BB.new(W,H,BB.TYPE_BB8)
    ui.theme(false)
    local function loop()
        local draw = require(app)(ui)
        local x,y,first
        while true do
            local l,t,w,h = draw(x,y)
            if l then
                screen:blitFrom(ui.canvas,l,t,l,t,w,h)
                assert(bridge.ink_refresh(l,t,w,h)>=0, "Refresh failed")
                if os.getenv("BENCH_DRY") and app=="counter" then
                    local frame = ffi.string(pixels,W*H)
                    first = first or frame
                    local file = assert(io.open("counter.pgm","wb"))
                    file:write("P5\n1272 1696\n255\n",frame)
                    file:close()
                end
            end
            local pos=bridge.ink_tap()
            assert(pos>=0,"Missing frame or interrupted input")
            x,y=pos%W,math.floor(pos/W)
            if ui.hit(x,y,1048,114,144) then
                if first then assert(first==ffi.string(pixels,W*H),"Reset failed") end
                return
            end
        end
    end
    local ok, err = xpcall(loop,debug.traceback)
    ffi.copy(pixels,original,W*H)
    local rc=bridge.ink_refresh(0,0,W,H)
    bridge.ink_close()
    if not ok then error(err) end
    assert(rc>=0,"Screen restoration failed")
end

return ui
