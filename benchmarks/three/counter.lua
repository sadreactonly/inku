return function(ui)
    local count, previousWidth = 0, 0
    return function(x,y)
        if not x then
            ui.canvas:fill(ui.bg)
            ui.header("LuaJIT Widgets")
            ui.text("Counter",56,636,600,true)
            ui.button("-",452,1048,false,96,176)
            ui.button("+",820,1048,true,96,176)
            ui.button("Reset",636,1280,false,48)
        elseif ui.hit(x,y,452,1048,176) then count=count-1
        elseif ui.hit(x,y,820,1048,176) then count=count+1
        elseif ui.hit(x,y,636,1280,144) then count=0
        else return end
        -- Clear both the old and new label extents when the number shrinks.
        if previousWidth > 0 then
            ui.canvas:paintRect(636-previousWidth,688,2*previousWidth,192,ui.bg)
        end
        local right = ui.text(tostring(count),192,636,784,true)
        local width = math.max(previousWidth,right-636+4)
        previousWidth = right-636+4
        if not x then return 0,0,1272,1696 end
        return 636-width,688,2*width,192
    end
end
