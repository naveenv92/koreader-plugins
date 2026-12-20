-- Dot Shelf 0.6 | KOReader 2026.07.2 | GPL-3.0-or-later
local Input = require("ui/widget/container/inputcontainer")
local UI = require("ui/uimanager")
local Device = require("device")
local Screen = Device.screen
local Geom = require("ui/geometry")
local Range = require("ui/gesturerange")
local BB = require("ffi/blitbuffer")
local Font = require("ui/font")
local Text = require("ui/widget/textwidget")
local Image = require("ui/widget/imagewidget")
local lfs = require("libs/libkoreader-lfs")
local log = require("logger")
local Plugin = Input:extend{ name="dotshelf", is_doc_only=false }
local View = Input:extend{ covers_fullscreen=true, modal=false, stop_events_propagation=true }
local K,W = BB.COLOR_BLACK,BB.COLOR_WHITE
local function round(n) return math.floor(n+0.5) end
local function name(path) return path:match("([^/]+)/?$") or path end
local function optional(fn)
    local ok,val=pcall(fn)
    if ok then return val end
    log.warn("Dot Shelf",val)
end
local function note(s)
    UI:show(require("ui/widget/infomessage"):new{text=s})
end
-- Restyle only normal, non-excluded "current book cover" sleep screens.
-- KOReader still owns the image, suspend, gesture lock, refresh and cleanup.
local sleepKey="dotshelf_sleep"
local function sleepEnabled() return G_reader_settings:readSetting(sleepKey)~=false end
local Sleep=Input:extend{}
local glyph={
    L={16,16,16,16,16,16,31},I={31,4,4,4,4,4,31},B={30,17,17,30,17,17,30},
    R={30,17,17,30,20,18,17},A={14,17,17,31,17,17,17},Y={17,17,10,4,4,4,4},
    F={31,16,16,30,16,16,16},E={31,16,16,30,16,16,31},S={15,16,16,14,1,1,30},
    P={30,17,17,30,16,16,16},G={14,17,16,23,17,17,14},
    ["0"]={14,17,19,21,25,17,14},["1"]={4,12,4,4,4,4,14},
    ["2"]={14,17,1,2,4,8,31},["3"]={30,1,1,14,1,1,30},
    ["4"]={2,6,10,18,31,2,2},["5"]={31,16,16,30,1,1,30},
    ["6"]={14,16,16,30,17,17,14},["7"]={31,1,2,4,8,8,8},
    ["8"]={14,17,17,14,17,17,14},["9"]={14,17,17,15,1,1,14},
    ["/"]={1,1,2,4,8,16,16},[" "]={},
}
local function matrix(dot,text,x,y,step,advance,radius)
    for i=1,#text do
        for row,bits in ipairs(glyph[text:sub(i,i)]) do
            for col=0,4 do
                if math.floor(bits/2^(4-col))%2==1 then
                    dot(x+(i-1)*advance+col*step,y+(row-1)*step,radius)
                end
            end
        end
    end
end
function Sleep:footer(bb)
    local w,h=self.dimen.w,self.dimen.h
    local function x(n) return round(n*w/1080) end
    local function y(n) return round(n*h/1440) end
    local function label(str,cy,width,size)
        local pts=math.max(8,round(x(size)*100/Screen:scaleBySize(100)))
        local t=Text:new{text=str,face=Font:getFace("scfont",pts),max_width=x(width),bold=true,fgcolor=K}
        local d=t:getSize()
        t:paintTo(bb,x(1020)-d.w,y(cy)-round(d.h/2))
        t:free()
    end
    local function dot(cx,cy,r)
        local radius=math.max(1,x(r))
        for dy=-radius,radius do
            local dx=round(math.sqrt(radius*radius-dy*dy))
            bb:paintRect(x(cx)-dx,y(cy)+dy,2*dx+1,1,K)
        end
    end
    if self.pages then
        local text="PAGE "..self.pages
        local step=math.min(6,690/(6*#text))
        matrix(dot,text,63,1344-3*step,step,6*step,step*.35)
    end
    if self.battery then label("BATT "..self.battery.."%",1344,260,28) end
    if self.progress then
        for i=1,40 do
            dot(65+(i-1)*21,1400,i<=round(self.progress*.4) and 6 or 2)
        end
        label(self.progress.."%",1400,127,28)
    else
        bb:paintRect(x(60),y(1400),x(960),2,K)
    end
end
function Sleep:paintTo(bb)
    local w,h=self.dimen.w,self.dimen.h
    local left,top=self.left,self.top
    local img=self[1]
    bb:paintRect(0,0,w,h,W)
    local gap=round(w*.012)
    local line=math.max(2,round(w*.0024))
    for i=0,1 do
        local pad=gap-i*line
        bb:paintRect(left-pad,top-pad,img.width+2*pad,img.height+2*pad,i==0 and K or W)
    end
    img:paintTo(bb,left,top)
    local ok,err=pcall(self.footer,self,bb)
    if not ok then log.warn("Dot Shelf footer",err) end
end
local function sleepLayout(ss,img)
    local w,h=Screen:getWidth(),Screen:getHeight()
    local iw,ih=img.image:getWidth(),img.image:getHeight()
    local scale=math.min(.88*w/iw,.83*h/ih)
    local cw,ch=math.max(1,round(iw*scale)),math.max(1,round(ih*scale))
    local layout=Sleep:new{dimen=Geom:new{x=0,y=0,w=w,h=h},[1]=img,
        left=round((w-cw)/2),top=round((.90*h-ch)/2)}
    local data=optional(function() return ss.ui.bookinfo:expandString("%c|%t|%p|%b") end) or ""
    local cur,total,pct,bat=data:match("^([^|]*)|([^|]*)|([^|]*)|([^|]*)$")
    if cur and cur:match("^%d+$") and total:match("^%d+$") and tonumber(total)>0 then
        layout.pages=cur.." / "..total
    end
    local number=tonumber((pct or ""):match("%d+"))
    layout.progress=number and math.min(100,number)
    layout.battery=(bat or ""):match("%d+") or optional(function() return Device:getPowerDevice():getCapacity() end)
    img.width,img.height=cw,ch
    img.rotation_angle,img.stretch_limit_percentage,img.scale_factor=nil,nil,nil
    return layout
end
local function installSleep()
    local ss=require("ui/screensaver")
    local shell=require("ui/widget/screensaverwidget")
    if ss.dotshelf_hook then return end
    local setup,init=ss.setup,shell.init
    if not setup or not init then return end
    ss.setup=function(self,...)
        local result=setup(self,...)
        self.dotshelf_frame=self.ui and self.prefix=="" and not self.overlay_message
            and self.screensaver_type=="cover" and self.image~=nil
            and G_reader_settings:readSetting("screensaver_type")=="cover" and sleepEnabled()
        if self.dotshelf_frame then self.show_message=false end
        return result
    end
    shell.init=function(self,...)
        local img=self.widget
        if ss.dotshelf_frame and img and img.image and img.image==ss.image and not img._bb then
            local ok,layout=pcall(sleepLayout,ss,img)
            if ok then self.widget=layout else log.warn("Dot Shelf sleep",layout) end
        end
        return init(self,...)
    end
    ss.dotshelf_hook=true
end

local key="dotshelf_auto"
-- The plugin module survives the reader/file-manager transition.
-- Only retain paths and page numbers, never the old UI or cover buffers.
local pending
function Plugin:init()
    optional(installSleep)
    if self.ui.document then return end
    self.ui.menu:registerToMainMenu(self)
    local saved=pending
    pending=nil
    if saved or G_reader_settings:isTrue(key) then
        UI:nextTick(function()
            if not self.ui.file_chooser or self.ui.tearing_down then return end
            if UI:getTopmostVisibleWidget()==self.ui or (saved and UI:isWidgetShown(self.ui)) then
                self:launch(saved)
            end
        end)
    end
end
function Plugin:addToMainMenu(items)
    items.dotshelf={text="Dot Shelf",sub_item_table={
        {text="Open library",callback=function() UI:nextTick(function() self:launch() end) end},
        {text="Open when file manager starts",checked_func=function() return G_reader_settings:isTrue(key) end,
         callback=function() G_reader_settings:saveSetting(key,not G_reader_settings:isTrue(key)) end},
        {text="Framed sleep cover",checked_func=sleepEnabled,
         callback=function() G_reader_settings:saveSetting(sleepKey,not sleepEnabled()) end},
    }}
end
function Plugin:launch(saved)
    if self.shelf_view and UI:isWidgetShown(self.shelf_view) then return end
    if not self.ui.file_chooser then return end
    if Screen:getWidth()>Screen:getHeight() then return note("Turn to portrait to open Dot Shelf.") end
    local ok,v=pcall(function() return View:new{fm=self.ui,owner=self,saved=saved} end)
    if ok then self.shelf_view=v UI:show(v) else log.warn("Dot Shelf",v) note("Dot Shelf could not start. See crash.log.") end
end
function View:init()
    self.dimen=Geom:new{x=0,y=0,w=Screen:getWidth(),h=Screen:getHeight()}
    self.scale=math.min(self.dimen.w/1080,self.dimen.h/1440)
    self.ox=round((self.dimen.w-1080*self.scale)/2)
    self.oy=round((self.dimen.h-1440*self.scale)/2)
    self.ges_events={}
    for _,g in ipairs({"tap","swipe"}) do
        self.ges_events[g=="tap" and "ShelfTap" or "ShelfSwipe"]={Range:new{ges=g,range=self.dimen}}
    end
    self.ges_events.ShelfHold={Range:new{ges="hold",range=self.dimen}}
    self.root=self.fm.file_chooser.path
    self.cache={}
    self.stack={}
    local state=self.saved
    self.saved=nil
    if state and lfs.attributes(state.root,"mode")=="directory" then
        self.root=state.root
        if not state.path or lfs.attributes(state.path,"mode")=="directory" then
            self.stack=state.stack
            self:load(state.path,state.path and state.page or 1)
            return
        end
    end
    self:load(nil,1)
end
function View:clear()
    for _,b in pairs(self.cache) do if b.img then b.img:free() end end
    self.cache={}
end
local function activeBooks()
    local list,seen={},{}
    local books=require("ui/widget/booklist")
    local function add(file)
        if type(file)~="string" or seen[file] then return end
        seen[file]=true
        if lfs.attributes(file,"mode")~="file" then return end
        local stats=optional(function() return books.getBookInfo(file) end)
        local progress=stats and tonumber(stats.percent_finished)
        if progress and progress>0 and progress<1 and stats.status~="complete" and stats.status~="abandoned" then
            list[#list+1]={path=file,is_file=true}
        end
    end
    add(G_reader_settings:readSetting("lastfile"))
    for _,entry in ipairs(require("readhistory").hist or {}) do add(entry.file) end
    return list
end
local function duration(seconds)
    local minutes=math.floor(seconds/60)
    if minutes<60 then return minutes.."m" end
    return ("%dh %02dm"):format(math.floor(minutes/60),minutes%60)
end
local function readingStats()
    local path=require("datastorage"):getSettingsDir().."/statistics.sqlite3"
    if lfs.attributes(path,"mode")~="file" then return end
    local db=require("lua-ljsqlite3/init").open(path,"ro")
    local ok,rows=pcall(db.exec,db,[[
        SELECT julianday('now','localtime','start of day') - julianday(day) AS ago,
               day >= date('now','localtime','start of year') AS this_year,
               count(*) AS pages, sum(seconds) AS elapsed
        FROM (
            SELECT date(start_time,'unixepoch','localtime') AS day, sum(duration) AS seconds
            FROM page_stat_data WHERE start_time <= strftime('%s','now') AND duration > 0
            GROUP BY day, id_book, page
        )
        GROUP BY day ORDER BY day DESC;
    ]])
    db:close()
    if not ok then error(rows) end
    local pages,time,yearPages,yearTime,streak=0,0,0,0,0
    -- Yesterday still counts while today is below ten minutes.
    local nextDay=1
    for i=1,rows and #rows.ago or 0 do
        local ago,n,seconds=tonumber(rows.ago[i]),tonumber(rows.pages[i]),tonumber(rows.elapsed[i])
        if ago==0 then pages,time=n,seconds end
        if tonumber(rows.this_year[i])==1 then
            yearPages,yearTime=yearPages+n,yearTime+seconds
        end
        if ago>nextDay and tonumber(rows.this_year[i])==0 then break end
        if (ago==0 or ago==nextDay) and seconds>=600 then
            streak=streak+1
            nextDay=ago+1
        end
    end
    return {pages,duration(time),yearPages,duration(yearTime),streak..(streak==1 and " day" or " days")}
end
function View:load(path,page)
    if not path and (not self.recent or self.path) then
        self.recent=activeBooks()
        self.stats=optional(readingStats)
    end
    local list=self.recent
    if path then
        list={}
        for _,item in ipairs(self.fm.file_chooser:genItemTableFromPath(path)) do
            if item.path and not item.is_go_up and item.path~=path and item.attr
               and (item.is_file or item.attr.mode=="directory") then
                table.insert(list,item)
            end
        end
    end
    self:clear()
    self.path,self.list=path,list
    self.rows=8
    if path then
        for _,entry in ipairs(list) do
            if entry.is_file then self.rows=4 break end
        end
    end
    self.stride=896/self.rows
    if path and self.rows==4 and #list<=2 then self.stride=448 end
    self.pages=math.max(1,math.ceil((#list-(path and 0 or 1))/(path and self.rows or 3)))
    self.page=math.min(self.pages,math.max(1,page))
end
local function finished(status,progress)
    return status=="complete" or (status~="abandoned" and (tonumber(progress) or 0)>=1)
end
function View:book(item,w,h)
    if not item then return end
    local f=item.path
    if self.cache[f] then return self.cache[f] end
    local info=self.fm.bookinfo
    local props=optional(function() return info:getDocProps(f) end) or {}
    local stats=optional(function() return require("ui/widget/booklist").getBookInfo(f) end) or {}
    local function clean(value)
        if type(value)=="table" then value=table.concat(value,", ") end
        if type(value)~="string" then return end
        value=value:gsub("[\r\n]+",", "):match("^%s*(.-)%s*$")
        if value~="" then return value end
    end
    local leaf=name(f)
    local stem=leaf:gsub("%.[^.]+$","")
    local title=clean(props.title) or clean(props.display_title)
    if not title or title==leaf or title==stem then
        title=stem:gsub("_+"," ")
        if not title:find("%s") then title=title:gsub("%-+"," ") end
        title=title:gsub("^%l",string.upper)
    end
    local author=clean(props.authors) or clean(props.author)
    if not author then
        local parent=f:match("([^/]+)/[^/]+$")
        local generic={books=true,documents=true,downloads=true,library=true,ebooks=true}
        author=parent and not generic[parent:lower()] and parent or "Unknown author"
    end
    local b={title=title,author=author,
             status=stats.status,progress=tonumber(stats.percent_finished)}
    if b.progress then b.progress=math.min(1,math.max(0,b.progress)) end
    b.finished=finished(b.status,b.progress)
    self.cache[f]=b
    b.img=optional(function()
        local image=info:getCoverImage(nil,f)
        if not image then return end
        local ratio=math.min(w/image:getWidth(),h/image:getHeight())*self.scale
        local widget=Image:new{image=image,width=math.max(1,round(image:getWidth()*ratio)),
            height=math.max(1,round(image:getHeight()*ratio)),image_disposable=true}
        widget:getSize()
        return widget
    end)
    return b
end
function View:draw(bb)
    local s=self.scale
    local function px(v) return round(v*s) end
    local function X(x) return self.ox+px(x) end
    local function Y(y) return self.oy+px(y) end
    local function rect(x,y,w,h,c)
        if w>0 then bb:paintRect(X(x),Y(y),px(w),px(h),c or K) end
    end
    local function dot(x,y,r,c)
        local radius=px(r)
        for dy=-radius,radius do
            local dx=round(math.sqrt(radius*radius-dy*dy))
            bb:paintRect(X(x)-dx,Y(y)+dy,2*dx+1,1,c or K)
        end
    end
    local function label(str,x,y,w,size,c,center,bold)
        local pts=math.max(8,round(px(size)*100/Screen:scaleBySize(100)))
        local t=Text:new{text=tostring(str):gsub("[\r\n]+"," "),face=Font:getFace("scfont",pts),
            bold=bold or false,max_width=px(w),fgcolor=c or K}
        local d=t:getSize()
        t:paintTo(bb,X(x)+(center and round((px(w)-d.w)/2) or 0),Y(y)-round(d.h/2))
        t:free()
    end
    local function progressRing(cx,cy,p,scale)
        for i=0,39 do
            local theta=math.pi*i/20
            dot(cx+127*scale*math.sin(theta),cy-127*scale*math.cos(theta),(p and i<round(p*40) and 9 or 4)*scale,W)
        end
        label(p and math.max(1,math.min(99,round(p*100))).."%" or "GO",cx-115*scale,cy,230*scale,59*scale,W,true,true)
    end
    local function soften(x,y,w,h)
        bb:lightenRect(X(x),Y(y),px(w),px(h),0.20)
    end
    local function cover(b,x,y,w,h)
        rect(x,y,w,h,K)
        rect(x+2,y+2,w-4,h-4,W)
        if b and b.img then
            local d=b.img:getSize()
            b.img:paintTo(bb,X(x)+round((px(w)-d.w)/2),Y(y)+round((px(h)-d.h)/2))
        else
            for j=0,6 do for i=0,4 do
                if (i+j)%3~=0 then dot(x+w/2+(i-2)*23,y+h*.39+(j-3)*23,7) end
            end end
            label(b and b.title or "OPEN FILES",x+15,y+h*.77,w-30,24,K,true,true)
        end
    end
    bb:paintRect(0,0,self.dimen.w,self.dimen.h,W)
    label(os.date("%H:%M"),34,35,150,30)
    rect(171,34,276,2)
    label("MENU",463,35,154,30,K,true,true)
    rect(612,34,226,2)
    local battery=optional(function() return Device:getPowerDevice():getCapacity() end)
    label(battery and ("BATT "..battery.."%") or "BATT --",850,35,204,30,K,true)
    local title=self.path and "FILES" or "LIBRARY"
    matrix(dot,title,42,98,15,92,6)
    label(self.path and "BACK" or "SEARCH",712,143,177,28,K,true,true)
    dot(985,143,46) dot(985,143,42,W)
    label("X",939,143,92,42,K,true)
    if not self.path then
        local y=#self.list==0 and 300 or 714
        rect(30,y-54,1020,2)
        for i,title in ipairs({"PAGES TODAY","TIME TODAY","PAGES YTD","TIME YTD","STREAK"}) do
            local x=30+(i-1)*204
            if i>1 then rect(x,y-34,2,68) end
            label(title,x,y-23,204,21,K,true)
            label(self.stats and self.stats[i] or "--",x+4,y+18,196,32,K,true,true)
        end
        rect(30,y+54,1020,2)
    end
    if self.path then
        label(name(self.path),36,262,1008,38,K,false,true)
        for j=1,self.rows do
            local i=(self.page-1)*self.rows+j
            local item=self.list[i]
            if item then
                local y=320+(j-1)*self.stride
                local mid=y+self.stride/2
                rect(34,y,1012,2)
                if item.is_file then
                    local large=self.stride==448
                    local w,h=large and 262 or 136,large and 390 or 194
                    local x=40+w+34
                    local tw=1030-x
                    local book=self:book(item,w,h)
                    if book.img then
                        local d=book.img:getSize()
                        book.img:paintTo(bb,X(40+w/2)-round(d.w/2),Y(mid)-round(d.h/2))
                    else
                        rect(40,mid-h/2,w,h)
                        rect(43,mid-h/2+3,w-6,h-6,W)
                        for a=-2,2 do for b=-3,3 do
                            if (a+b)%3~=0 then dot(40+w/2+a*w/7,mid+b*w/7,w/24) end
                        end end
                    end
                    local size=large and 42 or 36
                    local limit=math.floor(tw/(size*.63))
                    local first,rest=book.title,nil
                    for pos,word in book.title:gmatch("()(%S+)") do
                        if pos>1 then
                            local _,count=book.title:sub(1,pos+#word-1):gsub("[^\128-\191]","")
                            if count>limit then
                                first=book.title:sub(1,pos-1):gsub("%s+$","")
                                rest=book.title:sub(pos)
                                break
                            end
                        end
                    end
                    label(first,x,mid-(rest and size*1.55 or size*.87),tw,size,K,false,true)
                    if rest then label(rest,x,mid-size*.25,tw,size,K,false,true) end
                    local p=book.progress
                    local reading=p and p>0 and p<1 and book.status~="complete" and book.status~="abandoned"
                    local baseline=mid+size*1.22
                    label(book.author,x,baseline,(reading or book.finished) and tw-224 or tw,large and 33 or 28)
                    if book.finished then
                        label("FINISHED",x+tw-204,baseline,204,26,K,true,true)
                        soften(34,y+5,1012,self.stride-10)
                    elseif reading then
                        local left=x+tw-210
                        rect(left,baseline-8,122,16)
                        rect(left+2,baseline-6,118,12,W)
                        rect(left+2,baseline-6,math.max(1,118*p),12)
                        label(math.max(1,math.min(99,round(100*p))).."%",left+130,baseline,80,27,K,true,true)
                    end
                else
                    label(("%02d"):format(i),36,mid,95,27)
                    label(name(item.path),140,mid,730,35,K,false,true)
                    label("OPEN >",875,mid,170,25,K,true)
                end
            end
        end
        if #self.list==0 then label("Empty folder",40,550,1000,34,K,true) end
    elseif #self.list==0 then
        -- Open book drawn as a dot matrix, with a black Browse Files button.
        for side=-1,1,2 do
            for i=0,9 do
                for j=0,10 do
                    if i==0 or i==9 or j==0 or j==10 or (i>1 and i<8 and (j==3 or j==5)) then
                        dot(540+side*i*16,450+j*16+round(25*(1-i/9)^2),5)
                    end
                end
            end
        end
        label("No books in progress",40,732,1000,49,K,true,true)
        label("Choose a book from Files to begin.",30,807,1020,30,K,true)
        rect(317,895,446,106,K)
        label("BROWSE FILES  >",317,948,446,34,W,true,true)
    else
        rect(30,228,1020,420)
        for _,x in ipairs({30,1020}) do for _,y in ipairs({228,618}) do
            rect(x,y,30,30,W) dot(x==30 and 60 or 1020,y==228 and 258 or 618,30,K)
        end end
        local b=self:book(self.list[1],248,354)
        cover(b,58,261,248,354)
        label(b and (b.finished and "FINISHED" or "CONTINUE") or "WELCOME",338,308,405,26,W)
        local title_text=b and b.title or "Find a book"
        local a,z=title_text:match("^(.?.?.?.?.?.?.?.?.?.?.?.?.?.?.?.?)%s+(.+)$")
        if #title_text<=16 then a,z=nil,nil end
        label(a or title_text,338,389,403,39,W,false,true)
        if z then label(z,338,441,403,39,W,false,true) end
        label(b and b.author or "Tap to browse",338,510,399,27,W)
        local p=b and b.progress
        rect(338,560,378,16,W) rect(341,563,372,10,K)
        if p then rect(341,563,372*p,10,W) end
        progressRing(886,438,p,1)
        if b and b.finished then soften(29,227,1022,422) end
        for j=1,3 do
            local i=1+(self.page-1)*3+j
            local x=30+(j-1)*346
            local book=self:book(self.list[i],256,346)
            if book then
                cover(book,x+36,789,256,346)
                if book.progress and book.progress>0 and book.progress<1 and not book.finished then
                    soften(x+36,789,256,346)
                    dot(x+164,962,88,K)
                    progressRing(x+164,962,book.progress,0.6)
                end
                label(book.title,x,1175,322,29,K,false,true)
                label(book.author,x,1219,322,24)
                if book.finished then soften(x,788,329,458) end
            elseif j==1 then
                label("Open Files to browse your author folders",30,926,1020,32,K,true)
                break
            end
        end
    end
    rect(30,1260,1020,3)
    local tabs={"HOME","<",self.page.."/"..self.pages,">","FILES"}
    for j,text in ipairs(tabs) do
        local x=108+(j-1)*216
        local active=(j==1 and not self.path) or (j==5 and self.path)
        if j~=3 then dot(x,1348,62) if not active then dot(x,1348,58,W) end end
        label(text,x-90,1348,180,(j==2 or j==4) and 45 or 26,active and W or K,true,true)
    end
end
function View:paintTo(bb)
    local ok,err=pcall(self.draw,self,bb)
    if not ok and not self.failed then
        self.failed=true
        log.warn("Dot Shelf paint",err)
        UI:nextTick(function()
            self:onClose()
            note("Dot Shelf could not render. See crash.log.")
        end)
    end
end
function View:onCloseWidget()
    self:clear()
    self.owner.shelf_view=nil
end
function Plugin:onShowingReader()
    if self.shelf_view then self.shelf_view:onClose() end
end
function View:onClose()
    UI:close(self)
    UI:setDirty("all","full")
    return true
end
function View:onBack() return self:onClose() end
function View:onExit() self:onClose() end
function View:onSetDimensions() return self:onClose() end
function View:change(path,page)
    local ok,err=pcall(self.load,self,path,page)
    if not ok then log.warn("Dot Shelf files",err) note("Cannot read this folder.") end
    UI:setDirty(self,"full")
    return true
end
function View:step(delta)
    local n=self.page+delta
    if n>=1 and n<=self.pages then self:change(self.path,n) end
    return true
end
function View:fileAt(y)
    if self.path and y>=320 and y<1216 then
        return self.list[(self.page-1)*self.rows+math.floor((y-320)/self.stride)+1]
    end
end

-- Keep the sidecar and annotations. Only reset the two reader engines'
-- resume fields and the legacy position, leaving reading history intact.
local function resetPosition(file)
    local ds=require("docsettings")
    assert(ds:hasSidecarFile(file),"No saved book settings")
    local settings=ds:open(file)
    local summary=settings:readSetting("summary")
    assert((summary and summary.status=="complete") or settings:readSetting("percent_finished") or settings:readSetting("last_page")
        or settings:readSetting("last_xpointer") or settings:readSetting("last_percent"),
        "No saved position")
    settings:delSetting("last_page")
    settings:delSetting("last_xpointer")
    settings:delSetting("last_percent")
    settings:saveSetting("percent_finished",0)
    if summary and (summary.status=="complete" or summary.status=="abandoned") then
        summary.status="reading"
        settings:saveSetting("summary",summary)
    end
    assert(settings:flush(nil,true),"Could not save position")
    require("ui/widget/booklist").resetBookInfoCache(file)
end

function View:chooseBook(file)
    local function open()
        pending={root=self.root,path=self.path,page=self.page,stack=self.stack}
        self:onClose()
        self.fm:openFile(file)
    end
    local book=self.cache[file]
    if not book then
        local stats=optional(function() return require("ui/widget/booklist").getBookInfo(file) end)
        if not stats then return true end
        book={title=name(file),finished=finished(stats.status,stats.percent_finished)}
    end
    if not book.finished then open() return true end
    -- MultiConfirmBox closes after its callback. Wait until it is gone
    -- before launching the reader or reporting an unsuccessful save.
    UI:show(require("ui/widget/multiconfirmbox"):new{
        text="You’ve finished “"..book.title.."”. Start over?\n\nStart over resets your saved position and marks the book as Reading. Your notes, highlights and bookmarks stay.",
        choice1_text="Resume",
        choice1_callback=function() UI:nextTick(open) end,
        choice2_text="Start over",
        choice2_callback=function()
            UI:nextTick(function()
                local ok,err=pcall(resetPosition,file)
                if not ok then
                    log.warn("Dot Shelf restart",err)
                    note("Could not reset progress. The book was not opened.")
                    return
                end
                open()
            end)
        end,
    })
    return true
end

function View:onShelfHold(_,g)
    local item=self:fileAt((g.pos.y-self.oy)/self.scale)
    if not item or not item.is_file then return true end
    local file=item.path
    local book=self.cache[file]
    if not book or (not book.finished and (not book.progress or book.progress<=0)) then
        note("No saved progress to reset.")
        return true
    end
    UI:show(require("ui/widget/confirmbox"):new{
        text="Reset reading progress for “"..book.title.."”?\n\nThe book will reopen at the beginning. Highlights, bookmarks and reading history stay. Finished or on-hold status returns to Reading.",
        ok_text="Reset progress",
        ok_callback=function()
            local ok,err=pcall(resetPosition,file)
            if not ok then
                log.warn("Dot Shelf reset",err)
                note("Could not reset progress. Check the book settings and available storage.")
                return
            end
            self:clear()
            UI:setDirty(self,"full")
        end,
    })
    return true
end

function View:showMenu()
    self.fm.menu:onShowMenu()
    return true
end
function View:openFiles()
    -- Keep the Home page below the folder stack, including after a reader round-trip.
    local home=self.path and self.stack[1] or nil
    local page=not self.path and self.page or (home and not home.path and home.page) or 1
    self.stack={{page=page}}
    return self:change(self.root,1)
end
function View:goBack()
    local prev=table.remove(self.stack)
    return self:change(prev and prev.path,prev and prev.page or 1)
end
function View:onShelfSwipe(_,g)
    if g.direction=="south" then return self:showMenu() end
    if g.direction=="east" then
        if self.page==1 and self.path then return self:goBack() end
        return self:step(-1)
    end
    if g.direction=="west" then
        if not self.path and self.page==self.pages then return self:openFiles() end
        return self:step(1)
    end
    return true
end
function View:onShelfTap(_,g)
    local x,y=(g.pos.x-self.ox)/self.scale,(g.pos.y-self.oy)/self.scale
    if y<72 or (y<220 and x<680) then return self:showMenu() end
    if y>=1260 then
        if x<216 then self.stack={} return self:change(nil,1) end
        if x<432 then return self:step(-1) end
        if x>=864 then return self:openFiles() end
        if x>=648 then return self:step(1) end
        return true
    end
    if y<220 then
        if x>=905 then return self:onClose() end
        if x>=680 then
            if self.path then
                return self:goBack()
            end
            self:onClose()
            self.fm.filesearcher:onShowFileSearch()
        end
        return true
    end
    local item
    if self.path then
        item=self:fileAt(y)
    elseif #self.list==0 then
        if y>=865 and y<=1035 and x>=285 and x<=795 then return self:openFiles() end
        return true
    elseif y<=648 then
        item=self.list[1]
        if not item then return self:openFiles() end
    elseif y>=770 then
        if not self.list[2] then return self:openFiles() end
        item=self.list[2+(self.page-1)*3+math.floor(x/360)]
    end
    if item and item.is_file then
        return self:chooseBook(item.path)
    elseif item then
        table.insert(self.stack,{path=self.path,page=self.page})
        self:change(item.path,1)
    end
    return true
end
return Plugin
