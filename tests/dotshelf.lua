local function mock(n,v) package.loaded[n]=v return v end
local obj={}
function obj:extend(t) self.__index=self return setmetatable(t,self) end
function obj:new(t) t=self:extend(t) if t.init then t:init() end return t end
mock('ui/widget/container/inputcontainer',obj)
mock('ui/geometry',obj)
mock('ui/gesturerange',obj:extend{match=function(self,g) return self.ges==g end})
local screen={getWidth=function()return 1236 end,getHeight=function()return 1648 end,scaleBySize=function(_,x)return x*2 end}
mock('device',{screen=screen,getPowerDevice=function()return {getCapacity=function()return 84 end} end})
mock('ffi/blitbuffer',{COLOR_WHITE=1,COLOR_BLACK=0})
mock('ui/font',{getFace=function(_,_,p)return p end})
local function bounds(_,x,y,w,h)
 assert(x>=0 and y>=0 and x+w<=1236 and y+h<=1648)
end
local bb={paintRect=bounds}
local tints=0
function bb:lightenRect(x,y,w,h,by) bounds(self,x,y,w,h) assert(by==.20) tints=tints+1 end
local widget=obj:extend{getSize=function(t)return {w=t.width or math.min(t.max_width,#t.text*t.face),h=t.height or t.face*2} end,
 paintTo=function(t,_,x,y)local d=t:getSize() bounds(nil,x,y,d.w,d.h)end,free=function()end}
mock('ui/widget/textwidget',widget)
mock('ui/widget/imagewidget',widget)
mock('logger',{warn=function(...)error(table.concat({...},' '))end})
mock('libs/libkoreader-lfs',{attributes=function(f)if f~='missing' then return 'file' end end})
mock("datastorage",{getSettingsDir=function() return "/settings" end})
local days
mock("lua-ljsqlite3/init",{open=function(path,mode)
 assert(path=="/settings/statistics.sqlite3" and mode=="ro")
 return {exec=function() return days end,close=function() end}
end})
local history=mock('readhistory',{hist={}})
mock('ui/widget/booklist',{getBookInfo=function()return {percent_finished=.42} end})
local top
local ui=mock('ui/uimanager',{nextTick=function(_,fn)fn()end,show=function(_,v)top=v end,
 close=function(_,v)v:onCloseWidget()top=nil end,setDirty=function()end,getTopmostVisibleWidget=function()return top end})
local auto=false
G_reader_settings={readSetting=function()return 'missing' end,isTrue=function()return auto end,saveSetting=function(_,_,a)auto=a end}
local opened
local fm={menu={registerToMainMenu=function()end},bookinfo={getDocProps=function(_,f)return {title='The Secret Garden',authors='F. H. Burnett'}end,
getCoverImage=function(_,_,f)if f~='2' then return screen end end},
openFile=function(_,f)opened=f end,filesearcher={onShowFileSearch=function()opened='search'end},
file_chooser={path='/books',genItemTableFromPath=function(_,p)
 local items={{is_go_up=true,path='..'}}
 if p=='/books' then for j=1,12 do table.insert(items,{path='/books/Author '..j,attr={mode='directory'}})end
 else table.insert(items,{path=p..'/Book.epub',attr={mode='file'},is_file=true})end
 return items end}}
local ss=mock("ui/screensaver",{setup=function(self) self.show_message=true end})
local shell=mock("ui/widget/screensaverwidget",obj:extend{init=function(self) self.ready=true end})
local plugin=dofile('plugins/dotshelf.koplugin/main.lua')
local p=plugin:new{ui=fm}
local m={} p:addToMainMenu(m)
local function open() m.dotshelf.sub_item_table[1].callback() top:paintTo(bb) end
local function tap(x,y)
 assert(top.ges_events.ShelfTap[1]:match('tap'))
 top:onShelfTap(nil,{pos={x=x*top.scale,y=y*top.scale}})
 if top then top:paintTo(bb) end
end
open() tap(540,948) assert(#top.list==12) tap(750,1350) tap(223,348) assert(top.path=='/books/Author 9') tap(800,140) assert(top.page==2) tap(220,350) tap(222,365) assert(opened=='/books/Author 9/Book.epub')
for i=1,9 do history.hist[i]={file=tostring(i)}end
local function swipe(dir)
 top:onShelfSwipe(nil,{direction=dir})
 top:paintTo(bb)
end
open()
swipe("east") assert(not top.path and top.page==1)
swipe("west") assert(top.page==2)
tap(980,1350) assert(top.path=="/books" and top.page==1)
swipe("east") assert(not top.path and top.page==2)
swipe("west") swipe("west") assert(top.path=="/books" and top.page==1)
swipe("west") swipe("west") assert(top.page==2)
tap(220,350) assert(top.path=="/books/Author 9")
swipe("east") assert(top.path=="/books" and top.page==2)
swipe("east") assert(top.path=="/books" and top.page==1)
swipe("east") assert(not top.path and top.page==3)
tap(985,143)
print("PASS | right back, left forward, Files to Library, nested author folders, boundary pages")
open() assert(top.pages==3) top:onShelfSwipe(nil,{direction='west'}) tap(500,800) assert(opened=='6')
open() opened=nil tap(300,710) assert(not opened) tap(300,350) assert(opened=='1')
open() tap(780,120) assert(opened=='search')
open() tap(985,143) assert(top==nil)
open() top:onExit() assert(top==nil and p.shelf_view==nil)
m.dotshelf.sub_item_table[2].callback() top=fm plugin:new{ui=fm} assert(top.fm==fm)
print('PASS | layout bounds, empty history, missing file and cover, folders, back, pages, recent books, resume, search, close, startup')
local labels,images={},0
local old=widget.paintTo
function widget:paintTo(buffer,x,y)
 if self.text then labels[self.text]=x+self:getSize().w else images=images+1 end
 return old(self,buffer,x,y)
end
local root='/books/Adam Higginbotham'
local count=1
fm.file_chooser.path=root
fm.file_chooser.genItemTableFromPath=function()
 local items={}
 for i=1,count do items[i]={path=root..'/challenger-a-true-story-'..i..'.epub',is_file=true,attr={mode='file'}} end
 return items
end
fm.bookinfo.getDocProps=function(_,f)
 if f:find('1.epub',1,true) then return {title='Challenger',authors='Adam Higginbotham'} end
 return {authors=' '}
end
fm.bookinfo.getCoverImage=function(_,_,f) if f:find('1.epub',1,true) then return screen end end
for _,n in ipairs({1,2,3,4,5,9}) do
 count=n open() images=0 labels={}
 tap(980,1350)
 assert(images==1 and labels.Challenger and labels['Adam Higginbotham'])
 assert(top.pages==math.ceil(n/4))
 if n>1 then assert(labels['Challenger a true story 2']) end
 while top.page<top.pages do tap(750,1350) end
 tap(100,320+top.stride*((n-1)%4+.5))
 assert(opened==root..'/challenger-a-true-story-'..n..'.epub')
end
print('PASS | metadata, cover, slug fallback, missing artwork, last-row taps in 1/2/3/4/5/9-book folders')
-- Simulate a fresh file manager after leaving a book on page two.
auto=false
local attrs=package.loaded['libs/libkoreader-lfs']
function attrs.attributes(path) return path==root and 'directory' or 'file' end
local menuCount=0
function fm.menu:onShowMenu() menuCount=menuCount+1 end
function ui:isWidgetShown(w) return w==top end
local saved={percent_finished=.74,last_xpointer='xp',last_page=82,last_percent=.74,
 summary={rating=4,status='reading'},annotations={{text='highlight'},{page=3}}}
local writes=0
local settings={
 readSetting=function(_,k)return saved[k]end,
 delSetting=function(_,k)saved[k]=nil end,
 saveSetting=function(_,k,v)saved[k]=v end,
 flush=function() writes=writes+1 return root end,
}
local target=root..'/challenger-a-true-story-5.epub'
mock('docsettings',{hasSidecarFile=function(_,file)return file==target end,open=function(_,file)assert(file==target) return settings end})
local cacheCleared=false
mock('ui/widget/booklist',{getBookInfo=function(file)
 if file==target then return saved end
 if file:match('6.epub')then return {percent_finished=1}end
 if file:match('7.epub')then return {percent_finished=.58,status='complete'}end
 return {} end,resetBookInfoCache=function(file) assert(file==target) cacheCleared=true end})
mock('ui/widget/confirmbox',obj)
top=fm
local p2=plugin:new{ui=fm}
assert(top.path==root and top.page==3)
tap(310,1340)
assert(top.page==2)
labels={} top:paintTo(bb)
assert(labels['74%'] and not labels['58%'] and not labels['100%'] and not labels['0%'])
tap(500,38) top:onShelfSwipe(nil,{direction='south'}) assert(menuCount==2)
local view=top
local function hold()
 view:onShelfHold(nil,{pos={x=50,y=400*view.scale}})
 assert(top.ok_callback and top.ok_text=='Reset progress')
end
hold() top=view assert(writes==0 and saved.last_page==82)
hold() top.ok_callback() top=view
assert(cacheCleared and writes==1 and saved.percent_finished==0 and not saved.last_xpointer and not saved.last_page and not saved.last_percent)
assert(saved.annotations[1].text=='highlight' and saved.annotations[2].page==3 and saved.summary.rating==4)
labels={} top:paintTo(bb) assert(not labels['74%'])
tap(400,380) assert(opened==target)
local rd=plugin:new{ui={document={}},view={}}
rd:onShowingReader()
top=fm plugin:new{ui=fm} assert(top.path==root and top.page==2)
tap(985,143) top=fm plugin:new{ui=fm} assert(top==fm)
print('PASS | in-progress only, top menu, cancel, reset, annotations retained, cache refresh, reader return, one-shot restore')
mock('ui/widget/multiconfirmbox',obj)
local stats=package.loaded['ui/widget/booklist']
local completed=root..'/challenger-a-true-story-7.epub'
local full=root..'/challenger-a-true-story-6.epub'
local function prompt(y)
 local v=top
 v:onShelfTap(nil,{pos={x=180,y=y*v.scale}})
 assert(top.choice1_text=='Resume' and top.choice2_text=='Start over')
 return v,top
end
open() tap(980,1350) tap(750,1350)
labels={} tints=0 top:paintTo(bb)
assert(tints==2 and labels.FINISHED)
local prev,box=prompt(600)
top=prev assert(writes==1)
prev,box=prompt(600) top=prev box.choice1_callback()
assert(opened==full and writes==1)
top=fm plugin:new{ui=fm} top:paintTo(bb)
saved={summary={status='complete',rating=5},annotations={{text='kept'}}}
target=completed
prev,box=prompt(820) top=prev box.choice2_callback()
assert(opened==completed and writes==2 and saved.percent_finished==0 and saved.summary.status=='reading' and saved.summary.rating==5 and saved.annotations[1].text=='kept')
G_reader_settings.readSetting=function() return completed end
history.hist={{file=completed},{file=full},{file='other'}}
top=fm plugin:new{ui=fm} tap(98,1350)
labels={} tints=0 top:paintTo(bb)
assert(tints==0 and labels["No books in progress"] and labels["BROWSE FILES  >"])
tap(540,948) assert(top.path==root)
local cases={zero={percent_finished=0},held={percent_finished=.5,status="abandoned"},done={percent_finished=.83,status="complete"},a={percent_finished=.54},b={percent_finished=.3},new={},full={percent_finished=1}}
stats.getBookInfo=function(file)return cases[file] or {} end
history.hist={}
for i,f in ipairs({"zero","held","done","a","new","a","full","b"}) do history.hist[i]={file=f} end
labels={} tints=0
tap(100,1350) assert(#top.list==2 and top.list[1].path=="a" and top.list[2].path=="b")
assert(labels["54%"] and labels["30%"] and tints==1)
tap(980,1350) cases.a.percent_finished=0 cases.b.percent_finished=0 tap(100,1350)
assert(#top.list==0)
print("PASS | finished book dialog, zero, unknown, held and completed filters, deduplication, empty view, reset refresh")
local sleep=true
G_reader_settings.readSetting=function(_,k) if k=="screensaver_type" then return "cover" elseif k=="dotshelf_sleep" then return sleep end end
ss.ui={bookinfo={expandString=function() return "0|676|0|88" end}}
ss.prefix=""
ss.screensaver_type="cover"
for _,size in ipairs({{1000,1500},{2000,900},{500,500},{600,1300}}) do
 ss.image={getWidth=function()return size[1] end,getHeight=function()return size[2] end}
 ss:setup()
 assert(not ss.show_message)
 local img=widget:new{image=ss.image}
 local window=shell:new{widget=img}
 local lay=window.widget
 assert(window.ready and lay[1]==img and math.abs(2*lay.left+img.width-1236)<=1)
 assert(math.abs(img.width/img.height-size[1]/size[2])<.01)
 labels={} lay:paintTo(bb)
 assert(not labels["PAGE 0 / 676"] and labels["0%"] and labels["BATT 88%"]==labels["0%"])
 local dots=0
 lay:footer({paintRect=function(_,x,y,w,h)
    if y<1380*1648/1440 then dots=dots+1 end
 end})
 assert(dots>0)
end
sleep=false ss:setup() assert(ss.show_message)
sleep=true ss.prefix="poweroff_" ss:setup() assert(ss.show_message)
ss.prefix="" ss.screensaver_type="random_image" ss:setup() assert(ss.show_message)
ss.screensaver_type="cover" ss.image=nil ss:setup() assert(ss.show_message)
print("PASS | aspect ratio, centering, footer bounds, cover toggle, poweroff, excluded and missing covers")

local power=package.loaded['device']:getPowerDevice()
package.loaded['device'].getPowerDevice=function() return power end
for _,v in ipairs({0,84,100}) do
 power.getCapacity=function() return v end
 labels={} top:paintTo(bb) assert(labels['BATT '..v..'%'])
 labels={} tap(980,1350) assert(labels['BATT '..v..'%'])
 labels={} tap(100,1350) assert(labels['BATT '..v..'%'])
end
swipe('west') assert(top.path==root)
swipe('east') assert(not top.path)
print('PASS | BATT label, empty Home to Files and back')

days={ago={0,1,2,3,4},this_year={1,1,0,0,0},pages={8,27,4,3,2},elapsed={599,3601,600,599,900}}
tap(980,1350) labels={} tap(100,1350)
assert(labels["8"] and labels["35"] and labels["9m"] and labels["1h 10m"] and labels["2 days"])
days.elapsed[1]=600
tap(980,1350) labels={} tap(100,1350)
assert(labels["10m"] and labels["3 days"])
days.ago={0,2}
tap(980,1350) labels={} tap(100,1350)
assert(labels["1 day"])
print("PASS | daily and annual totals, ten-minute threshold, year boundary and missed day")
