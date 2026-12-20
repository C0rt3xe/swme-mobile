@tool
extends RefCounted
## Native rendition of the original SWME workspace. One shared Core, audio clock and selection.
const Core=preload("res://studio/core.gd")
const BG=Color("040b1d")
const SURF=Color("101a2a")
const FIELD=Color("1c2b40")
const DARK=Color("0a1424")
const LINE=Color("26364b")
const FG=Color("eef6ff")
const MUTED=Color("a6bad0")
const NOTE=Color("88deff")
const EV=Color("62e9cf")
const FX=Color("baaaff")
const REV=Color("fbc06d")
const PLAY=Color("ff788f")
const SEL=Color("1d3b52")
const HOVER=Color("263b51")
const DANGER=Color("ff8394")
const MINT=Color("6dd6ad")
const BLACK=Color("05203a")
const EVENTS=["SHAKE","FLASH","TEXT","NOTE_SPEED","NOTES_FLOW_LEFT","NOTES_FLOW_RIGHT","NOTES_BOUNCE_ON","NOTES_BOUNCE_OFF","CAMERA_BOB_ON","CAMERA_BOB_OFF","NOTES_WAVE_ON","NOTES_WAVE_OFF","NOTES_SPIN_ON","NOTES_SPIN_OFF","NOTE_PUSH_ON","NOTE_PUSH_OFF","BLACKOUT","BG_COLOR","DISCO","HUD_HIDE","HUD_SHOW"]
const NAMES=["Тряска","Вспышка","Текст","Скорость","Поток ←","Поток →","Прыжки вкл","Прыжки выкл","Качание вкл","Качание выкл","Волна вкл","Волна выкл","Вращение вкл","Вращение выкл","Толчок вкл","Толчок выкл","Затемнение","Цвет фона","Диско","Скрыть HUD","Показать HUD"]
const EFFECTS=["Волна","Глитч","Хроматик","Дуотон","Постеризация","Радиальное размытие","Инверсия","Телевизор","Полутон","Монохром","Пиксели","Финал","Пепел","Вода","Дред"]
var h
var regular:Font
var bold:Font
var mono:Font
var mono_bold:Font
var fields={}
var used={}
var nodes:Control
var query=""
var hover_id=""
var fade={}
var update_hover=false
var widths={}
var panel_names=["Проект","Аудио","Стрелки","Таймлайн","Инспектор","Палитра"]
var panel_icons=["folder","wave","music","roll","inspect","stack"]
var thumb_revision=-1
var thumb_width=-1
var thumb_points=[]
var layout_choice=3
var selected_part=0

func font(names:PackedStringArray,weight:int):
	var f=SystemFont.new()
	f.font_names=names
	f.font_weight=weight
	f.subpixel_positioning=TextServer.SUBPIXEL_POSITIONING_AUTO
	f.hinting=TextServer.HINTING_NORMAL
	return f

func _init(owner):
	h=owner
	regular=font(["Segoe UI","Roboto","Noto Sans","Arial"],400)
	bold=font(["Segoe UI","Roboto","Noto Sans","Arial"],600)
	mono=font(["Consolas","DejaVu Sans Mono","Courier New"],400)
	mono_bold=font(["Consolas","DejaVu Sans Mono","Courier New"],600)
	nodes=Control.new()
	nodes.name="StudioFields"
	nodes.mouse_filter=Control.MOUSE_FILTER_IGNORE
	h.add_child(nodes)
	nodes.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func transform(active):
	nodes.visible=active
	h.classic_ink=active
	if active:
		h.font_normal=regular
		h.font_bold=bold
	else: h.setup_skin()

func draw_text(r:Rect2,t,sz=13,c=FG,strong=false,middle=false,f=null):
	if r.size.x<=3: return
	sz=maxi(11,sz)
	var face:Font=f if f else (bold if strong else regular)
	var y=roundf(r.get_center().y+(face.get_ascent(sz)-face.get_descent(sz))*0.5)
	var text=str(t).replace("\n"," ").left(150)
	h.draw_string(face,Vector2(roundf(r.position.x),y),text,HORIZONTAL_ALIGNMENT_CENTER if middle else HORIZONTAL_ALIGNMENT_LEFT,floorf(r.size.x),sz,c)

func chip(r:Rect2,id:String,t="",ico="",state=0,tip="",sz=13,value=null):
	if not r.has_area(): return
	var acc=h.accent
	var bg=[FIELD,acc,SURF.lerp(acc,0.14),Color.TRANSPARENT,Color.TRANSPARENT,FIELD][state]
	var edge=Color(acc,0.26) if state==2 else Color.TRANSPARENT
	var col=[FG,BLACK,acc.lightened(0.32),Color("c8d8e9"),Color(MUTED,0.38),DANGER][state]
	var k=fade.get(id,0.0)
	if k>0 and state!=4:
		bg=bg.lerp(acc.lightened(0.1) if state==1 else HOVER,k)
		edge=edge.lerp(Color(MUTED,0.45) if state==0 else LINE,k)
		if state==3: col=col.lerp(FG,k)
	if h.dragging.get("id")==id and state!=4:
		bg=SEL
		col=FG
	if bg.a or edge.a: h.box(r,bg,mini(8,roundi(r.size.y/2)),edge)
	var face=bold if state in [1,2] else regular
	if ico and t:
		var span=face.get_string_size(t,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x
		var x=r.get_center().x-(span+26)*0.5
		h.symbol(Vector2(x+9,r.get_center().y),ico,col,18)
		draw_text(Rect2(x+26,r.position.y,span+2,r.size.y),t,sz,col,state in [1,2])
	elif ico: h.symbol(r.get_center(),ico,col,18)
	else: draw_text(r,t,sz,col,state in [1,2],true)
	if state!=4: h.hit(r,id,value,tip if tip else t)

func tick(dt):
	if fields.has("search") and fields.search.has_focus() and fields.search.text!=query:
		query=fields.search.text
		h.list_scroll=0
		h.queue_redraw()
	var id=h.hover if not h.open_sheet and nodes.visible else ""
	if id!=hover_id:
		hover_id=id
		update_hover=true
	if not update_hover: return
	if id!="": fade[id]=fade.get(id,0.0)
	update_hover=false
	for key in fade.keys():
		var dst=1.0 if id==key else 0.0
		fade[key]=move_toward(fade[key],dst,dt*7.5)
		if fade[key]==0: fade.erase(key)
		elif fade[key]!=dst: update_hover=true
	h.queue_redraw()

func card(r:Rect2,title="",ico="",height=40):
	h.box(r,SURF,16,LINE)
	if not title: return
	h.stroke(r.position.x+1,r.position.y+height-0.5,r.end.x-1,r.position.y+height-0.5,LINE)
	h.symbol(Vector2(r.position.x+22,r.position.y+height*0.5),ico,MUTED,18)
	draw_text(Rect2(r.position.x+40,r.position.y,r.size.x-40,height),title,14,FG,true)

func slider(r:Rect2,id,v):
	var k=clampf(v,0,1)
	var x=r.position.x+7
	var w=r.size.x-14
	var y=r.get_center().y
	h.box(Rect2(x,y-3.5,w,7),Color("284261"),4,Color("456384"))
	if k>0.01: h.box(Rect2(x,y-3.5,w*k,7),h.accent,4)
	h.draw_circle(Vector2(x+w*k,y),7,h.accent,true,-1,true)
	h.hit(r,id)

func field(id:String,r:Rect2,value,caption="",item=null,placeholder=""):
	if r.size.x<26 or r.size.y<18: return
	if caption:
		draw_text(Rect2(r.position.x,r.position.y-21,r.size.x,18),caption,12,MUTED)
	used[id]=true
	var line:LineEdit
	if not fields.has(id):
		line=LineEdit.new()
		fields[id]=line
		nodes.add_child(line)
		line.name="Field_"+id
		line.add_theme_font_override("font",regular)
		line.add_theme_font_size_override("font_size",12)
		line.add_theme_color_override("font_color",FG)
		line.add_theme_color_override("font_placeholder_color",MUTED)
		line.add_theme_color_override("caret_color",FG)
		line.add_theme_color_override("selection_color",SEL)
		for state in ["normal","focus","read_only"]:
			var style=h.style(FIELD,LINE if state!="focus" else h.accent,8)
			style.content_margin_bottom=2
			style.content_margin_top=2
			style.content_margin_left=6
			style.content_margin_right=5
			line.add_theme_stylebox_override(state,style)
		line.placeholder_text=placeholder
		line.select_all_on_focus=true
		line.virtual_keyboard_type=LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL if (value is float or value is int) else LineEdit.KEYBOARD_TYPE_DEFAULT
		line.text_submitted.connect(func(_text): line.release_focus())
		line.focus_exited.connect(finish_field.bind(id))
		line.gui_input.connect(field_key.bind(id))
		if id=="search":
			line.text_changed.connect(func(s):
				query=s
				h.list_scroll=0
				h.queue_redraw())
	else: line=fields[id]
	line.position=r.position.round()
	line.size=r.size.floor()
	line.visible=true
	if not line.has_focus():
		var text=JSON.stringify(value,"",false,true).trim_suffix(".0") if value is float else str(value)
		if text!=line.text: line.text=text
		line.set_meta("initial",text)
		line.set_meta("ref",item if item!=null else {})
		line.set_meta("rev",h.doc.revision)

func field_key(e,id):
	if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:
		var line=fields[id]
		if id=="search":
			query=""
			h.list_scroll=0
			line.text=""
		else: line.text=line.get_meta("initial")
		line.release_focus()
		line.accept_event()
		h.queue_redraw()

func finish_field(id):
	if not h or not h.is_inside_tree() or id=="search": return
	var line=fields[id]
	var val=line.text
	if val==line.get_meta("initial"): return
	var d=h.doc
	var c=d.data
	var n=val.replace(",",".")
	var v=n.to_float() if n.is_valid_float() else NAN
	var ok=false
	if line.get_meta("rev")!=d.revision:
		line.text=line.get_meta("initial")
		h.queue_redraw()
		return
	match id:
		"title","artist","diff","travel":
			if (id=="title" and not val.strip_edges()) or (id=="diff" and not (v>=0 and v<=100)) or (id=="travel" and not (v>0 and v<=100000)):
				ok=false
			else:
				d.project(val if id=="title" else c.title,val if id=="artist" else c.artist,v if id=="travel" else c.noteTravelTime,v if id=="diff" else d.meta.get("difficulty",5))
				ok=true
		"bpm","offset":
			var pts=d.points()
			pts[0]["bpm" if id=="bpm" else "time"]=v
			ok=d.tempo(pts)
		"time","duration","speed","text","color":
			var item=line.get_meta("ref")
			if id=="text": ok=d.edit(item,{"text":val})
			elif id=="color":
				if Color.html_is_valid(val): ok=d.edit(item,{"color":"#"+Color.html(val).to_html(false)})
			elif is_finite(v) and v>=0 and (id!="speed" or (v>=0.25 and v<=4)) and (id!="duration" or v>0 or item.type in ["FLASH","BG_COLOR"]):
				ok=d.edit(item,{id:v})
	if not ok:
		line.text=line.get_meta("initial")
		h.notify("Проверьте значение поля")
	h.queue_redraw()

func begin():
	used.clear()
	nodes.visible=true
	h.draw_rect(Rect2(Vector2.ZERO,h.size),BG)
	h.sidebar=Rect2()
	h.preview_rect=Rect2()
	var custom=h.board.working and h.page=="editor"
	var y=0 if custom else header()
	if h.module_name!="" and not custom:
		h.box(Rect2(0,y,h.size.x,36),Color("332332"),0)
		draw_text(Rect2(12,y,h.size.x-144,36),"Core   ·   "+h.module_name,13,DANGER,true)
		chip(Rect2(h.size.x-125,y+2,120,32),"revoke","Отозвать","x",5)
		y+=36
	if not custom and (h.page=="editor" or not h.compact): y=transport(y)
	var gap=4 if h.slim else (8 if h.compact else 12)
	var foot=0 if h.slim else (24 if h.compact else 28)
	var body=Rect2(gap,y+gap,h.size.x-2*gap,h.size.y-y-2*gap-foot)
	if custom:
		foot=0
		h.board.editor()
	elif h.page=="builder" and h.board.working: h.board.builder(body)
	elif h.page=="editor": workspace(body)
	elif h.compact:
		if h.page=="builder": h.draw_layout(body)
		else: h.draw_assembly(body)
	elif h.page=="builder": builder(body)
	else: assembly(body)
	if h.dragging.get("id")=="paletteDrag" and h.plot.has_point(h.pointer):
		var item=h.dragging.value
		var t=h.doc.snap(h.at(h.pointer),h.dragging.exact)
		var kind=h.track_index({"type":item})
		var loc=h.xy(clampf((t-h.offset)*h.zoom,0,h.axis(h.plot.size)),h.cross(h.plot.size)*(h.lane_base(kind)+maxi(0,h.drop_row(h.pointer,kind))+0.5)/h.row_count())
		var c=lane_color(kind)
		h.draw_line(h.xy(h.axis(loc-h.plot.position),0),h.xy(h.axis(loc-h.plot.position),h.cross(h.plot.size)),c,1.5)
		h.draw_circle(loc,6,c,true,-1,true)
		var tip=Rect2(clampf(h.pointer.x-88,4,h.size.x-180),maxf(h.pointer.y-45,4),176,31)
		h.box(tip,FIELD,7,c)
		draw_text(tip,short_name(item)+"  ·  "+h.stamp(t),12,FG,true,true)
	h.update_preview()
	if foot: status(foot)
	for key in fields:
		if not used.has(key): fields[key].visible=false

func header():
	var w=h.size.x
	var height=40 if h.slim else (52 if h.compact else 60)
	var y=height*0.5
	h.draw_rect(Rect2(0,0,w,height),SURF)
	h.stroke(0,height-0.5,w,height-0.5,LINE)
	var icon_sz=28 if h.compact else 36
	var start=8 if w<700 else (12 if h.compact else 16)
	h.draw_texture_rect(h.art.texture("swme"),Rect2(start,y-icon_sz/2,icon_sz,icon_sz),false)
	if w>=700:
		draw_text(Rect2(start+icon_sz+8,0,59,height),"SWME",18,FG,true)
		var bx=start+icon_sz+70
		draw_text(Rect2(bx,y-10,29,20),"2.0",12,MUTED,false,true,mono)
		h.stroke(bx+44,y-11,bx+44,y+11,LINE)
		chip(Rect2(bx+59,y-17,80,34),"files","Файлы","folder",3)
	else: chip(Rect2(start+icon_sz+1,y-18,36,36),"files","","folder",3,"Файлы")
	var navw=36 if h.compact else 112
	for i in 3:
		var id=["editor","assembly","builder"][i]
		var name=["Редактор","Сборка","Интерфейс"][i]
		var ww=[108,96,120][i] if not h.compact else 32
		var xx=w*0.5+([-164,-52,48][i] if not h.compact else minf(-52,w*0.5-220)+i*navw)
		chip(Rect2(xx,y-(16 if h.compact else 18),ww,32 if h.compact else 36),id,"" if h.compact else name,["roll","stack","layout"][i],2 if h.page==id else 3,name)
	if w>=700:
		var right=w-start
		chip(Rect2(right-96,y-16,96,32),"export","Экспорт","export",1)
		chip(Rect2(right-140,y-17,36,34),"settings","","settings",3,"Настройки")
		chip(Rect2(right-243,y-17,94,34),"modules","Модули","modules",2 if h.doc.rules else 3)
	else:
		for i in 3:
			chip(Rect2(w-40-(2-i)*36,y-16,32,32),["modules","settings","export"][i],"",["modules","settings","export"][i],[3,3,1][i])
	return height

func transport(top):
	var w=h.size.x
	var height=40 if h.slim else (48 if h.compact else 56)
	var m=top+height*0.5
	h.draw_rect(Rect2(0,top,w,height),SURF)
	h.stroke(0,top+height-0.5,w,top+height-0.5,LINE)
	var x=16 if not h.compact else 4
	var full=w>=1040
	if h.compact:
		chip(Rect2(x,m-16,32,32),"more","","more",3,"Инструменты")
		x+=32
		if w>=735:
			chip(Rect2(x,m-16,32,32),"report","","check",3,"Проверить")
			chip(Rect2(x+32,m-16,32,32),"preview","","screen",3,"Превью")
			x+=64
	if w>=372:
		chip(Rect2(x,m-18,36,36),"start","","start",3,"В начало")
		x+=36 if h.compact else 44
	var d=32 if h.compact else 36
	var cx=x+d*0.5
	h.draw_circle(Vector2(cx,m),d*0.5,h.accent.lightened(0.1*fade.get("play",0.0)),true,-1,true)
	h.symbol(Vector2(cx,m),"pause" if h.playing else "play",BLACK,21)
	h.hit(Rect2(x,m-d*0.5,d,d),"play",null,"Пробел · пуск или пауза")
	x+=d+(8 if h.compact else 12)
	var ms=13 if w<=460 else 17
	var tw=76 if w<=460 else 100
	draw_text(Rect2(x,top,tw,height),h.stamp(h.time),ms,FG,true,false,mono_bold)
	x+=tw
	if full:
		draw_text(Rect2(x,top,88,height),"/ "+h.stamp(h.duration),12,MUTED,false,false,mono)
		x+=92
		h.stroke(x,m-11,x,m+11,LINE)
		x+=13
	var bpm=str(snappedf(h.doc.segment(h.time).bpm,0.001)).trim_suffix(".0")
	var bw=64 if h.compact else (96 if h.doc.segments.size()>1 or bpm.length()>4 else 76)
	chip(Rect2(x,m-16,bw,32),"tempo",("• " if h.doc.segments.size()>1 and not h.compact else "")+bpm+(" BPM" if not h.compact or bpm.length()<=4 else ""),"",2 if h.doc.segments.size()>1 else 0,"Карта темпа",12 if h.compact else 13)
	x+=bw+(4 if h.compact else 8)
	if w-x>=124:
		var rate=str(h.rate).trim_suffix(".0")+"×"
		chip(Rect2(x,m-16,32 if rate.length()<3 else (40 if h.compact else 52),32),"rate",rate,"",0,"Скорость",12)
		x+=55
	if h.page!="editor": return top+height
	var right=w-16 if not h.compact else w-4
	if w>=940:
		chip(Rect2(right-34,m-17,34,34),"preview","","screen",3,"Игровое превью   F6")
		right-=38
		chip(Rect2(right-34,m-17,34,34),"report","","check",3,"Проверка карты")
		right-=40
	if right-x>=(468 if not h.compact else 401):
		var length=101 if not h.compact else 73
		slider(Rect2(right-length,m-16,length,32),"zoomBar",clampf((h.zoom-22)/478,0,1))
		right-=length
		if not h.compact:
			chip(Rect2(right-26,m-16,26,32),"zin","","zoom",3,"Приблизить")
			right-=31
		chip(Rect2(right-60,m-17,60,34),"division","1/"+str(h.doc.division)+"   ˅","",0,"Деление сетки")
		right-=70
		chip(Rect2(right-30,m-15,30,30),"grid","","grid",2 if h.doc.snapping else 3,"Привязка")
		right-=42
		h.stroke(right,m-12,right,m+12,LINE)
		right-=13
		h.box(Rect2(right-104,m-19,104,38),BG,9,LINE)
		for i in 3:
			chip(Rect2(right-100+i*33,m-15,30,30),["pen","multi","hand"][i],"",["pen","pointer","hand"][i],2 if [not h.multi and not h.hand,h.multi,h.hand][i] else 3,["Кисть","Выделение рамкой","Панорама"][i])
		right-=117
		h.stroke(right,m-11,right,m+11,LINE)
		right-=11
	for id in ["redo","undo"]:
		var empty=h.doc.history.is_empty() if id=="undo" else h.doc.future.is_empty()
		right-=34
		chip(Rect2(right,m-17,34,34),id,"",id,4 if empty else 3,"Отменить" if id=="undo" else "Повторить")
		right-=6
	return top+height

func status(foot):
	var y=h.size.y-foot
	var w=h.size.x
	h.draw_rect(Rect2(0,y,w,foot),SURF)
	h.stroke(0,y+0.5,w,y+0.5,LINE)
	var d=h.doc
	var notes=d.data.notes.size()
	var fx=0
	for n in d.data.events:
		if n.type in Core.FX: fx+=1
	var name=("Пример • " if not h.compact and h.path_now=="" and d.data.title=="Polar Orbit" else "")+d.data.title
	var x=16
	var tw=minf(204 if not h.compact else w*0.34,regular.get_string_size(name,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x+16)
	draw_text(Rect2(x,y,tw-4,foot),name+(" *" if d.dirty else ""),12,MUTED)
	x+=tw
	draw_text(Rect2(x,y,minf(152,w-x-(96 if h.compact and w>370 else 0)),foot),"Ноты %d · EV %d · FX %d"%[notes,d.data.events.size()-fx,fx],11,MUTED)
	if w>900:
		var s="Shift + клик — выделить несколько · Ctrl + колесо — масштаб"
		if d.chosen:
			var a=0
			for n in d.chosen:
				if n.type in Core.DIRECTIONS: a+=1
			s="В выделении   ·   Ноты %d   ·   События и FX %d"%[a,d.chosen.size()-a]
		draw_text(Rect2(x+152,y,w-x-320,foot),s,12,MUTED)
	var r=Rect2(w-93 if h.compact else w-113,y,90 if h.compact else 110,foot)
	if w>370:
		var valid=not d.issues and (not h.has_sound or d.last_time<=h.duration)
		draw_text(r,"✓ Проверено" if valid else "Есть замечания",12,MINT if valid else REV,false,true)
		h.hit(r,"report")

func workspace(body):
	var horizontal=not h.compact
	var p=h.profile()
	var slots=p.get("slots",DEFAULT_SLOTS)
	var x=body.position.x
	var y=body.position.y
	var w=body.size.x
	var height=body.size.y
	var center=body
	if horizontal:
		var left=clampf(roundf((w-24)*0.18) if p.left==214 else p.left,172,w*0.25) if p.palette else 0.0
		var right=clampf(roundf((w-24)*0.2) if p.right==264 else p.right,198,w*0.27) if p.preview else 0.0
		widths={"left":left,"right":right}
		var cl=left+12 if left else 0
		var cr=right+12 if right else 0
		if left:
			var r=Rect2(body.end.x-left if p.mirror else x,y,left,height)
			var ph=roundf((height-24)*0.38)
			var ah=roundf((height-24)*0.33)
			panel(slots[0],Rect2(r.position.x,y,left,ph))
			panel(slots[1],Rect2(r.position.x,y+ph+12,left,ah))
			panel(slots[2],Rect2(r.position.x,y+ph+ah+24,left,height-ph-ah-24))
			h.hit(Rect2(r.position.x-12 if p.mirror else r.end.x,y,12,height),"resize","left","Изменить ширину")
		if right:
			var r=Rect2(x if p.mirror else body.end.x-right,y,right,height)
			var ih=roundf((height-12)*0.37)
			panel(slots[3],Rect2(r.position.x,y,right,ih))
			panel(slots[4],Rect2(r.position.x,y+ih+12,right,height-ih-12))
			h.hit(Rect2(r.end.x if p.mirror else r.position.x-12,y,12,height),"resize","right","Изменить ширину")
		center=Rect2(x+(cr if p.mirror else cl),y,w-cl-cr,height)
	elif not h.slim and height>475 and p.palette:
		var ph=clampf(roundf((height-12)*0.295),156,232)
		var base=y if p.mirror else body.end.y-ph
		var half=(w-12)/2.0
		inspector(Rect2(x,base,half,ph))
		audio(Rect2(x+half+12,base,half,ph))
		center.size.y-=ph+12
		if p.mirror: center.position.y+=ph+12
	if not horizontal and p.preview and not h.slim and center.size.y>315:
		var ph=minf(150,center.size.y*0.245)
		h.box(Rect2(center.position.x,center.position.y,center.size.x,ph),DARK,7,LINE)
		h.preview_rect=Rect2(center.get_center().x-ph*0.28125,center.position.y,ph*0.5625,ph)
		h.hit(h.preview_rect,"preview")
		center.position.y+=ph+8
		center.size.y-=ph+8
	if h.vertical:
		h.draw_roll(center)
		if h.dragging.get("id")=="boxSelect":
			var sel=Rect2(h.gesture_start,h.pointer-h.gesture_start).abs().intersection(h.plot)
			if sel.has_area(): h.box(sel,Color(h.accent,0.18),2,h.accent)
	else: timeline(center)

func project(r):
	var cap=40 if r.size.y>=236 else 32
	card(r,"Проект","folder",cap)
	h.hit(Rect2(r.position.x,r.position.y,r.size.x,cap),"project",null,"Параметры карты")
	var c=h.doc.data
	var x=r.position.x+12
	var y=r.position.y+cap+8
	var w=r.size.x-24
	var half=(w-8)*0.5
	var step=minf(54,(r.size.y-cap-8)/4.0)
	if step<39:
		draw_text(Rect2(x,y,w,29),c.title,14,FG,true)
		draw_text(Rect2(x,y+30,w,22),c.artist,12,MUTED)
		chip(Rect2(x,r.end.y-42,w,32),"project","Параметры","roll",0)
		return
	var hh=clampf(step-24,19,27)
	var py=y+step-hh-5
	field("title",Rect2(x,py,w,hh),c.title,"Название")
	field("artist",Rect2(x,py+step,w,hh),c.artist,"Артист")
	field("bpm",Rect2(x,py+step*2,half,hh),c.bpm,"Начальный BPM" if w>=205 else "BPM")
	field("diff",Rect2(x+half+8,py+step*2,half,hh),h.doc.meta.get("difficulty",5),"Сложность")
	field("offset",Rect2(x,py+step*3,half,hh),c.gridOffset,"Сдвиг, с")
	field("travel",Rect2(x+half+8,py+step*3,half,hh),c.noteTravelTime,"Полёт, мс")

func audio(r):
	var cap=40 if r.size.y>=214 else 32
	card(r,"Аудио","wave",cap)
	var x=r.position.x+(8 if h.compact else 12)
	var y=r.position.y+cap+4
	var w=r.size.x-(16 if h.compact else 24)
	draw_text(Rect2(x,y,w*0.55,21),h.doc.data.get("audioFile","Без трека"),12,FG,true)
	draw_text(Rect2(x,y+19,w*0.55,19),h.stamp(h.duration),12,MUTED,false,false,mono)
	slider(Rect2(x+w*0.54,y+8,w*0.46,27),"volBar",h.volume)
	y+=44
	var hh=minf(32,(r.end.y-y-20)/3.0)
	if hh<22:
		chip(Rect2(x,y,w,31),"audio","Аудио…","wave")
		return
	for i in 4:
		var v=i/2
		chip(Rect2(x+(i%2)*(w+8)*0.5,y+v*(hh+6),(w-8)*0.5,hh),["audio","cut","autoBpm","sync"][i],["Аудио…","Обрезать","Авто BPM","Сдвиг"][i],"",0,"",12)
	chip(Rect2(x,y+2*(hh+6),w,hh),"generate","Генератор нот","fx",0,"",12)

func arrows(r):
	var cap=40 if r.size.y>160 else 32
	card(r,"Стрелки","music",cap)
	var x=r.position.x+12
	var y=r.position.y+cap+6
	var w=(r.size.x-32)/3
	var hh=minf(28,(r.end.y-y-16)/4.0)
	for i in 12:
		if i==11: break
		var rr=Rect2(x+(i%3)*(w+4),y+floori(i/3.0)*(hh+4),w,hh)
		if i==4:
			chip(rr,"addCursor","","plus",0,"Поставить стрелку на курсор")
			continue
		var idx=i if i<4 else i-1
		var k=Core.DIRECTIONS[idx]
		chip(rr,"pick"+str(idx),"","",2 if h.brush==k else 0,h.note_name(k),12,k)
		h.arrow(rr.get_center(),idx,(h.accent if h.brush==k else Color("c8d8e9")) if idx<8 else REV,14)

func inspector(r):
	var cap=32 if h.compact else 40
	card(r,"Инспектор","inspect",cap)
	h.hit(Rect2(r.position.x,r.position.y,r.size.x,cap),"inspect")
	var x=r.position.x+(8 if h.compact else 12)
	var y=r.position.y+cap+8
	var w=r.end.x-x-(8 if h.compact else 12)
	if h.doc.chosen.is_empty():
		draw_text(Rect2(x,y,w,26),"Нет выделения",13,FG,true)
		draw_text(Rect2(x,y+28,w,22),"Выберите объект",12,MUTED)
		chip(Rect2(x,y+61,w,30),"project","Параметры","roll",0,"",12)
		return
	var n=h.doc.chosen[0]
	var idx=h.track_index(n)
	var color=lane_color(idx)
	h.box(Rect2(x,y,36,36),SEL,8)
	if idx<10: h.arrow(Vector2(x+18,y+18),idx,color,16)
	else: h.symbol(Vector2(x+18,y+18),"event" if idx==10 else "fx",color)
	draw_text(Rect2(x+44,y,w-45,18),h.note_name(n.type) if h.doc.chosen.size()==1 else "Выбрано  "+str(h.doc.chosen.size()),13,FG,true)
	draw_text(Rect2(x+44,y+18,w-45,19),"Стрелка" if idx<10 else ("Событие" if idx==10 else "Эффект"),12,MUTED)
	h.hit(Rect2(x,y,w,36),"inspect")
	y+=44
	var avail=r.end.y-y
	if h.doc.chosen.size()==1 and avail>=134 and idx<10:
		draw_text(Rect2(x,y,w,18),"Направление",12,MUTED)
		chip(Rect2(x,y+20,w,27),"changeDirection","","",0,"Направление")
		h.arrow(Vector2(x+12,y+34),idx,FG,12)
		draw_text(Rect2(x+24,y+20,w-42,27),h.note_name(n.type),12)
		h.symbol(Vector2(x+w-14,y+34),"down",FG,14)
		y+=53
	if r.end.y-y>=82 and h.doc.chosen.size()==1:
		var both=Core.can_stretch(n) and w>=186
		var fw=(w-8)*0.5 if both else w
		field("time",Rect2(x,y+20,fw,27),n.time,"Время, с",n)
		if both: field("duration",Rect2(x+fw+8,y+20,fw,27),Core.length_of(n),"Длина, с",n)
		y+=54
	if r.end.y-y>71 and idx>=10:
		chip(Rect2(x,y,w,28),"inspect","Свойства","pen",0,"",12)
		y+=34
	if r.end.y-y>=30:
		chip(Rect2(x,y,(w-8)*0.5,28),"duplicate","Копия","",0,"",12)
		chip(Rect2(x+(w+8)*0.5,y,(w-8)*0.5,28),"remove","Удалить","",5,"",12)
	else: chip(Rect2(x,r.end.y-31,w,26),"inspect","Правка","pen",0,"",12)

func short_name(k):
	if k in Core.FX: return EFFECTS[Core.FX.find(k)]
	if k in EVENTS: return NAMES[EVENTS.find(k)]
	return k

func palette(r):
	h.sidebar=r
	card(r,"Палитра","stack")
	h.hit(Rect2(r.position.x,r.position.y,r.size.x,40),"palette")
	var x=r.position.x+12
	var y=r.position.y+48
	var w=r.size.x-24
	chip(Rect2(x,y,(w-8)*0.5,32),"events","События","",3 if h.tab_fx else 2)
	chip(Rect2(x+(w+8)*0.5,y,(w-8)*0.5,32),"fx","FX","",2 if h.tab_fx else 0)
	field("search",Rect2(x,y+40,w,28),query,"",null,"Поиск")
	y+=72
	var pool=Core.FX if h.tab_fx else EVENTS
	if query!="":
		pool=pool.filter(func(k):return (short_name(k)+" "+k).to_lower().contains(query.to_lower()))
	var count=maxi(0,int((r.end.y-y-5)/32))
	h.list_scroll=clampi(h.list_scroll,0,maxi(0,pool.size()-count))
	if not pool: draw_text(Rect2(x,y,w,32),"Нет совпадений",12,MUTED)
	for i in mini(count,pool.size()):
		var k=pool[i+h.list_scroll]
		var col=FX if h.tab_fx else EV
		var rr=Rect2(x,y+i*32,w,32)
		var opacity=0.16 if h.brush==k else 0.11*fade.get("pick"+k,0.0)
		if opacity>0: h.box(rr,Color(col,opacity),6)
		h.draw_circle(rr.position+Vector2(12,16),3.5,col,true,-1,true)
		draw_text(Rect2(rr.position+Vector2(29,0),rr.size-Vector2(30,0)),short_name(k),13,FG,false)
		h.hit(rr,"pick"+k,k,"Перетащите на таймлайн или нажмите дважды для вставки на курсоре")
	if count and pool.size()>count:
		h.box(Rect2(r.end.x-5,y+(r.end.y-y)*h.list_scroll/pool.size(),3,(r.end.y-y-6)*count/pool.size()),LINE,1)

func lane_color(i):
	return h.lane_color(i)

func timeline(r):
	var cap=32 if h.slim else (35 if h.compact else 40)
	card(r,"Таймлайн","roll",cap)
	var x=r.position.x+1
	var y=r.position.y+cap
	var right=r.end.x-1
	var w=right-x
	var overview_h=0 if h.slim else 38
	var foot=0 if h.slim else (27 if h.compact else 33)
	if w>336: chip(Rect2(right-196,y-cap+2,84,cap-4),"fitAll","Вся карта","",3,"Показать всю карту",12)
	chip(Rect2(right-112,y-cap+2,104,cap-4),"turn","Повернуть","turn",3,"Вертикальный таймлайн",12)
	var left=53 if w<480 else 74
	var bottom=r.end.y-1-foot-overview_h
	var top=clampf((bottom-y)*0.16,62,108)
	if bottom-y<190: top=clampf((bottom-y)*0.29,30,53)
	var px=x+left
	h.plot=Rect2(px,y+top,w-left,maxf(1,bottom-y-top))
	h.ruler=Rect2(px,y,w-left,top)
	h.overview=Rect2(x,bottom,w,overview_h)
	h.offset=clampf(h.offset,0,maxf(0,h.duration-h.span()*0.8))
	var lane=h.plot.size.y/h.row_count()
	h.draw_rect(h.plot,DARK)
	h.hit(h.plot,"plot")
	h.hit(h.ruler,"ruler",null,"Перемотка по звуковой волне")
	draw_text(Rect2(x+12,y+2,left-13,21),"Время",11,MUTED,true)
	if top>66: h.symbol(Vector2(x+left*0.5,y+top*0.5+2),"wave",MUTED,18)
	draw_text(Rect2(x,y+top-23,left,21),"+ BPM",11,EV,true,true)
	h.hit(Rect2(x,y+top-26,left,26),"addBpm",null,"Вставить смену темпа")
	for index in h.row_count():
		var i=h.row_kind(index)
		var ty=h.plot.position.y+index*lane
		var col=lane_color(i)
		if i%2: h.draw_rect(Rect2(px,ty,w-left,lane),Color(FG,0.02))
		if i==8 or i==9: h.draw_rect(Rect2(px,ty,w-left,lane),Color(REV,0.025))
		var band=Rect2(x,ty,left,lane)
		if i<10:
			h.arrow(Vector2(x+left*0.34,ty+lane*0.5),i,col,minf(15,lane*0.72))
			var tag="%02d"%(i+1) if i<8 else ("R" if i==8 else "B")
			draw_text(Rect2(x+left*0.63-10,ty,20,lane),tag,10,MUTED,true,true,mono_bold)
		else:
			var tag="FX" if i==11 else ("EV" if left==53 or h.doc.rows[0]>1 else "События")
			if h.doc.rows[i-10]>1: tag+=" "+str(index-h.lane_base(i)+1)
			if lane>10: draw_text(band,tag,11,col,true,true)
		h.hit(band,"lane",i,h.note_name(h.lane_name(i)))
		h.stroke(x,ty, right,ty,Color("334b62") if i==10 else Color(LINE,0.57))
	timeline_grid(y,top,px,right,bottom,lane*10)
	timeline_objects(lane)
	if overview_h:
		overview(h.overview)
		var sy=bottom+overview_h
		h.stroke(x,sy,right,sy,LINE)
		var xx=x+15
		for i in 4:
			var title=["Ноты","Реверс","События","FX"][i]
			h.draw_circle(Vector2(xx,sy+foot*0.5),3.4,[NOTE,REV,EV,FX][i],true,-1,true)
			draw_text(Rect2(xx+8,sy,54,foot),title,11,MUTED)
			xx+=[51,61,68,37][i]
		if w>306: draw_text(Rect2(right-83,sy,80,foot),str(roundi(h.zoom))+" px/s",12,MUTED,false,true,mono)

func timeline_grid(y,top,px,right,bottom,note_height):
	var start=h.offset
	var b=floori(h.doc.beat_at(start)*h.doc.division)
	var prev=-100.0
	var final_t=h.offset+h.span()
	var next_line=px-1
	for j in range(4000):
		var idx=b+j
		var beat=float(idx)/h.doc.division
		var t=h.doc.time_at(beat)
		if t>final_t: break
		var q=px+(t-start)*h.zoom
		if q<next_line: continue
		next_line=q+2.5
		var whole=idx%h.doc.division==0
		var measure=idx%(h.doc.division*4)==0
		var col=Color("304861") if measure else (LINE if whole else Color("132136"))
		if measure:
			var ww=minf(right-q,(h.doc.time_at(beat+1)-t)*h.zoom)
			h.draw_rect(Rect2(q,y+top,ww,note_height),Color(NOTE,0.03))
		h.stroke(roundf(q)+0.5,y+21,roundf(q)+0.5,bottom,col)
		var every=1
		while every*60.0*h.zoom/h.doc.segment(t).bpm<54: every*=2
		if whole and idx%(h.doc.division*every)==0 and q-prev>=50 and right-q>(55 if absf(t-roundf(t))>0.02 else 36):
			var text=h.stamp(t,false)
			if absf(t-roundf(t))>0.02: text=h.stamp(t).left(7)
			draw_text(Rect2(q+5,y+2,minf(61,right-q-5),21),text,11,FG if measure else MUTED,true,false,mono_bold)
			prev=q
	if h.wave:
		var window=minf(h.duration,900.0)
		var step=window/h.wave.size()
		var cy=y+top*0.52+4
		var available=maxf(3.0,minf(cy-y-21,y+top-cy))
		for i in range(0,int(right-px),2):
			var a=start+i/h.zoom
			if a>window: break
			var ii=clampi(floori(a/step),0,h.wave.size()-1)
			var end=mini(h.wave.size(),ceili((a+2.0/h.zoom)/step))
			var peak=h.wave[ii]
			for k in range(ii+1,end): peak=maxf(peak,h.wave[k])
			var amp=maxf(0.5,minf(1.0,peak*1.04)*available)
			h.stroke(px+i+0.5,cy-amp,px+i+0.5,cy+amp,Color(h.accent,0.88 if a>=h.time else 0.40),1.0)
	if h.doc.segments.size()>1:
		for idx in h.doc.segments.size():
			var pt=h.doc.segments[idx]
			var q=px+(pt.time-start)*h.zoom
			if q<px or q>right-12: continue
			h.stroke(q,y+19,q,bottom,Color(EV,0.59))
			var flag=Rect2(q,y+top-21,minf(67,right-q),19)
			h.box(flag,EV,4)
			draw_text(flag,str(pt.bpm).trim_suffix(".0")+" BPM",11,BLACK,true,true,mono_bold)
			h.hit(flag,"marker",idx,"Темп · тяните для смены позиции")
	h.stroke(px,y,px,bottom,LINE)

func timeline_objects(lane):
	var px=h.plot.position.x
	var right=h.plot.end.x
	var y=h.ruler.position.y
	var bottom=h.plot.end.y
	var start=h.offset
	var final_t=start+h.span()
	var top_item=h.doc.chosen[0] if h.doc.chosen.size()==1 else null
	for key in ["notes","events"]:
		var list=h.doc.data[key]
		var first=list.bsearch_custom({"time":start-1.25},Core.earlier) if key=="notes" and not h.dragging else 0
		for i in range(first,list.size()):
			var obj=list[i]
			if obj.time>final_t+0.5 and not h.dragging: break
			if obj.time+Core.length_of(obj)<start-0.5 and not h.dragging: continue
			if not is_same(obj,top_item): object(obj,lane)
	if top_item: object(top_item,lane)
	if h.dragging.get("id")=="boxSelect":
		var rect=Rect2(h.gesture_start,h.pointer-h.gesture_start).abs().intersection(h.plot)
		if rect.has_area(): h.box(rect,Color(h.accent,0.18),2,h.accent)
	if h.dragging.get("id")=="marker":
		var q=clampf(px+(h.doc.segments[h.dragging.value].time-h.offset)*h.zoom+h.pointer.x-h.gesture_start.x,px,right)
		h.stroke(q,y,q,bottom,EV,2)
	var line_x=roundf(px+(h.time-start)*h.zoom)+0.5
	if line_x>=px and line_x<right:
		var mobile=h.fixed_layout and not h.board.working
		var cursor=Color("ff6459") if mobile else PLAY
		h.stroke(line_x,y,line_x,bottom,cursor,2 if mobile else 1.2)
		h.draw_colored_polygon(PackedVector2Array([Vector2(maxf(px,line_x-6),y),Vector2(minf(right,line_x+6),y),Vector2(minf(right,line_x+6),y+6),Vector2(line_x,y+12),Vector2(maxf(px,line_x-6),y+6)]),cursor)

func overview(r):
	h.draw_rect(r,BG)
	if thumb_width!=r.size.x or thumb_revision!=h.doc.revision:
		thumb_points.clear()
		thumb_revision=h.doc.revision
		thumb_width=r.size.x
		var used_pixels={}
		for obj in h.doc.data.notes:
			var xx=roundi(r.size.x*obj.time/h.duration)
			var i=h.track_index(obj)
			if used_pixels.has(xx*12+i) or xx>r.size.x: continue
			used_pixels[xx*12+i]=true
			thumb_points.append(Vector3(xx,5+i*2.6,i))
	for v in thumb_points:
		h.draw_rect(Rect2(r.position+Vector2(v.x,v.y),Vector2(2,4)),REV if v.z>=8 else NOTE)
	var a=h.offset*r.size.x/h.duration
	var window=Rect2(r.position.x+a+1,r.position.y+1,minf(r.size.x-a-2,r.size.x*h.span()/h.duration),r.size.y-2)
	if window.has_area():
		h.draw_rect(window,Color(NOTE,0.12))
		h.draw_rect(window,Color(NOTE,0.69),false,1)
	var px=r.position.x+h.time*r.size.x/h.duration
	h.stroke(px,r.position.y,px,r.end.y,PLAY,1.5)
	var tip=Vector2(px,r.position.y)
	h.draw_colored_polygon(PackedVector2Array([Vector2(maxf(px-4,r.position.x),tip.y),Vector2(minf(px+4,r.end.x),tip.y),tip+Vector2(0,6)]),PLAY)
	h.hit(r,"mapScroll",null,"Обзор карты · перетащите окно")

func object(o,lane):
	var i=h.track_index(o)
	var selected=h.doc.chosen.size()==h.doc.data.notes.size()+h.doc.data.events.size() or h.doc.index_of(o)>=0
	var t=o.time
	var d=Core.length_of(o)
	var grip=h.dragging.get("grip","")
	if selected and h.dragging.get("id")=="object" and (grip=="" or is_same(h.dragging.value,o)):
		if grip!="end": t+=h.drag_delta
		if grip=="end": d+=h.drag_delta
		if grip=="start": d-=h.drag_delta
	var color=lane_color(i)
	var xx=h.plot.position.x+(t-h.offset)*h.zoom
	var region=h.row_region(h.track_row(o),lane)
	if region.size.y<=0: return
	var yy=region.get_center().y
	lane=region.size.y
	var size=clampf(lane*0.70,7,29)
	var hh=minf(27,size)
	var mid=Vector2(xx,yy)
	var rect=Rect2()
	if i<10 or (not Core.can_stretch(o) and d<=0):
		if xx<h.plot.position.x or xx>h.plot.end.x: return
		if i<10:
			rect=Rect2(mid-Vector2.ONE*size/2,Vector2.ONE*size).intersection(h.plot)
			h.box(rect,color,5)
			if rect.size.x>=size*0.5: h.arrow(mid,i,BLACK,minf(size*0.63,18))
		else:
			h.draw_colored_polygon(PackedVector2Array([mid+Vector2.UP*5,mid+Vector2.RIGHT*5,mid+Vector2.DOWN*5,mid+Vector2.LEFT*5]),color)
			rect=Rect2(mid-Vector2.ONE*8,Vector2.ONE*16)
	else:
		var len=d*h.zoom
		var ww=maxf(26,len)
		rect=Rect2(xx-(ww-len)/2,yy-hh/2,ww,hh).intersection(h.plot)
		if not rect.has_area(): return
		h.box(rect,Color(color,0.19),5)
		if len<7:
			h.draw_colored_polygon(PackedVector2Array([mid+Vector2.UP*4,mid+Vector2.RIGHT*4,mid+Vector2.DOWN*4,mid+Vector2.LEFT*4]),color)
		elif rect.size.x>35 and hh>=13:
			draw_text(Rect2(rect.position.x+7,rect.position.y,rect.size.x-14,rect.size.y),short_name(o.type),11,color,true)
		if rect.size.x>10:
			for q in [rect.position.x+4,rect.end.x-4]:
				h.stroke(q,yy-hh*0.32,q,yy+hh*0.32,color,2.5)
	if selected: h.box(rect.grow(2),Color.TRANSPARENT,7,FG)
	elif rect.has_point(h.pointer) and not h.dragging: h.box(rect.grow(1),Color(FG,0.13),6,Color(FG,0.6))
	var area=rect.grow(2).intersection(h.plot)
	if h.fixed_layout and not h.board.working:
		area=rect.grow_individual(3,7,3,7).intersection(region)
	h.hit(area,"object",o,h.note_name(o.type)+"  ·  "+h.stamp(o.time))

func columns(r):
	var side=255.0 if r.size.x>=1200 else 210.0
	var left=Rect2(r.position.x,r.position.y,side,r.size.y)
	var center=Rect2(left.end.x+12,r.position.y,r.size.x-2*(side+12),r.size.y)
	var right=Rect2(r.end.x-side,r.position.y,side,r.size.y)
	for rr in [left,center,right]: card(rr)
	return [left.grow(-16),center.grow(-16),right.grow(-16)]

func builder(body):
	var panels=columns(body)
	var l=panels[0]
	var c=panels[1]
	var r=panels[2]
	var profile=h.prefs[h.edit_variant]
	draw_text(Rect2(l.position.x,l.position.y,l.size.x,25),"Компоненты",14,FG,true)
	var slots=profile.get("slots",DEFAULT_SLOTS)
	var ids=slots.slice(0,3)+[3]+slots.slice(3)
	if profile.mirror: ids=slots.slice(3)+[3]+slots.slice(0,3)
	if h.edit_variant=="compact":
		ids=[4,1,3] if profile.mirror else [3,4,1]
		if layout_choice not in ids: layout_choice=3
	var y=l.position.y+36
	for i in ids:
		var active=profile[side_key(i)] if i!=3 else true
		var tile=Rect2(l.position.x,y,l.size.x,31)
		if layout_choice==i: h.box(tile,SEL,7)
		var col=h.accent if layout_choice==i else (FG if active else MUTED)
		h.symbol(Vector2(l.position.x+17,y+15),panel_icons[i],col,14)
		draw_text(Rect2(l.position.x+34,y,l.size.x-62,31),panel_names[i],13,col)
		h.hit(tile,"node"+str(i),i)
		y+=34
	h.stroke(l.position.x,y+8,l.end.x,y+8,LINE)
	chip(Rect2(l.position.x,y+28,l.size.x,35),"layers","Слои","stack")
	chip(Rect2(l.position.x,y+72,l.size.x,35),"position","Позиция","turn")
	chip(Rect2(l.position.x,y+116,l.size.x,35),"props","Размеры","roll")
	chip(Rect2(c.position.x,c.position.y+40,184,30),"advanced","Полный конструктор","layout",2)
	draw_text(Rect2(c.position.x,c.position.y,165,34),"Конструктор",18,FG,true)
	var x=c.end.x
	chip(Rect2(x-110,c.position.y,110,34),"editor","Применить","check",1)
	chip(Rect2(x-231,c.position.y,113,34),"variant","Широкий" if h.edit_variant=="wide" else "Компактный","",0)
	chip(Rect2(x-271,c.position.y,33,34),"uiRedo","","redo",0 if h.pref_future else 4)
	chip(Rect2(x-310,c.position.y,33,34),"uiUndo","","undo",0 if h.pref_past else 4)
	var area=Rect2(c.position.x,c.position.y+77,c.size.x,c.size.y-153)
	draw_text(Rect2(c.position.x+200,c.position.y+40,180,29),"Холст   "+str(int(area.size.x))+" px",12,MUTED)
	h.box(area,DARK,8,LINE)
	var rect=area.grow(-13)
	var widths2=[profile.left if profile.palette else 0,500,profile.right if profile.preview else 0]
	var total=widths2[0]+widths2[1]+widths2[2]
	if h.edit_variant=="compact":
		var small=Rect2(rect.get_center().x-minf(178,rect.size.x*0.5),rect.position.y,minf(rect.size.x,356),rect.size.y)
		var height=small.size.y*0.29 if profile.palette else 0
		var ph=(small.size.y-height)*0.24 if profile.preview else 0
		var top=small.position.y+height if profile.mirror else small.position.y
		if ph:
			var preview=Rect2(small.position.x+5,top+5,small.size.x-10,ph-10)
			h.box(preview,FIELD,8,LINE)
			draw_text(preview,"Превью",12,FG,false,true)
			h.hit(preview,"switchNode","preview")
		builder_tile(Rect2(small.position.x,top+ph,small.size.x,small.size.y-height-ph),3)
		if height:
			for j in 2:
				builder_tile(Rect2(small.position.x+small.size.x*j/2,small.position.y if profile.mirror else small.end.y-height,small.size.x/2,height),[4,1][j])
	else:
		var xx=rect.position.x
		for i in ([2,1,0] if profile.mirror else [0,1,2]):
			if widths2[i]==0: continue
			var ww=rect.size.x*widths2[i]/total
			var cells=[slots.slice(0,3),[3],slots.slice(3)][i]
			var yy=rect.position.y
			for j in cells.size():
				var hh=rect.size.y*[[0.38,0.33,0.29],[1.0],[0.37,0.63]][i][j]
				builder_tile(Rect2(xx,yy,ww,hh),cells[j])
				yy+=hh
			xx+=ww
	chip(Rect2(c.position.x,area.end.y+10,107,34),"layoutSave","↓ .swui","save")
	chip(Rect2(c.position.x+116,area.end.y+10,104,34),"layoutOpen","Импорт","folder")
	chip(Rect2(c.position.x+229,area.end.y+10,96,34),"resetLayout","Сброс","undo")
	draw_text(Rect2(c.position.x,area.end.y+50,c.size.x,25),"Перетащите одну боковую панель на другую, чтобы поменять их местами." if h.edit_variant=="wide" else "Выберите панель, чтобы настроить раскладку.",12,MUTED)
	draw_text(Rect2(r.position.x,r.position.y,r.size.x,24),"Свойства",14,FG,true)
	draw_text(Rect2(r.position.x,r.position.y+39,r.size.x,27),panel_names[layout_choice],15,h.accent,true)
	y=r.position.y+85
	var key=side_key(layout_choice)
	var title=("Вертикальный" if profile.vertical else "Горизонтальный") if layout_choice==3 else ("Показана" if profile[key] else "Скрыта")
	chip(Rect2(r.position.x,y,r.size.x,36),"switchNode",title,"down",2 if profile[key] else 0,"",13,key)
	if layout_choice!=3 and h.edit_variant=="wide":
		var k="left" if key=="palette" else "right"
		draw_text(Rect2(r.position.x,y+59,r.size.x,25),"Размер   "+str(int(profile[k]))+" px",12,MUTED)
		slider(Rect2(r.position.x,y+90,r.size.x,35),"widthBar",(profile[k]-150)/270)
	h.stroke(r.position.x,y+154,r.end.x,y+154,LINE)
	draw_text(Rect2(r.position.x,y+173,r.size.x,28),"Цвет",14,FG,true)
	for i in 4:
		var rr=Rect2(r.position.x+i*41,y+210,31,31)
		h.box(rr,h.ACCENTS[i],7)
		if h.prefs.theme==i: h.symbol(rr.get_center(),"check",BLACK,16)
		h.hit(rr,"swatch"+str(i),i)
	chip(Rect2(r.position.x,y+270,r.size.x,32),"settings","Настройки","settings")

	if h.dragging.get("id")=="swapPanel" and h.drag_ready:
		var dest=drop_slot(h.pointer)
		for target in h.targets:
			if target.id=="tile"+str(dest) or target.id=="node"+str(dest):
				h.box(target.r,Color(h.accent,0.16),7,h.accent)
		var tag=Rect2(clampf(h.pointer.x-60,3,h.size.x-123),maxf(3,h.pointer.y-45),120,32)
		h.box(tag,h.accent,7)
		draw_text(tag,panel_names[layout_choice],12,BLACK,true,true)

func builder_tile(rect,i):
	var tile=rect.grow(-5)
	h.box(tile,SURF,10,h.accent if i==layout_choice else LINE)
	var m=tile.get_center()
	h.symbol(m-Vector2(0,12),panel_icons[i],FG,20)
	draw_text(Rect2(tile.position.x,m.y+2,tile.size.x,26),panel_names[i],12,FG,false,true)
	h.hit(tile,"tile"+str(i),i)

func assembly(body):
	var panels=columns(body)
	var l=panels[0]
	var c=panels[1]
	var r=panels[2]
	var parts=h.assembly.parts
	draw_text(Rect2(l.position.x,l.position.y,l.size.x,24),"Части   ·   "+str(parts.size()),14,FG,true)
	for i in 5:
		var title=["Добавить .swpart","Из текущей карты","Новая сборка","Открыть проект","Сохранить проект"][i]
		var id=["partOpen","partSave","newAssembly","openAssembly","asmSave"][i]
		chip(Rect2(l.position.x,l.position.y+36+46*i+(24 if i>1 else 0),l.size.x,34),id,title,["plus","export","","folder","save"][i],1 if i==0 else 0)
	var area=Rect2(c.position.x,c.position.y+62,c.size.x,c.size.y-208)
	draw_text(Rect2(c.position.x,c.position.y,c.size.x-134,35),"Сборка   ·   "+(h.assembly.project if h.assembly.project else h.doc.data.title),18,FG,true)
	chip(Rect2(c.end.x-118,c.position.y,118,35),"arrange","Подряд","stack",0 if parts else 4)
	draw_text(Rect2(r.position.x,r.position.y,r.size.x,27),"Инспектор части",14,FG,true)
	if not parts:
		area.size.y=minf(area.size.y,195)
		h.box(area,DARK,10)
		h.symbol(area.position+Vector2(48,49),"stack",FG,34)
		draw_text(Rect2(area.position.x+28,area.position.y+74,area.size.x-50,32),"Соберите карту из фрагментов",18,FG,true)
		draw_text(Rect2(area.position.x+28,area.position.y+116,area.size.x-50,24),"Загрузите части авторов или выберите отрезок открытой карты.",13,FG)
		draw_text(Rect2(area.position.x+28,area.position.y+144,area.size.x-50,23),"Файлы .swpart можно перетащить в окно вместе.",12,MUTED)
		draw_text(Rect2(r.position.x,r.position.y+38,r.size.x,24),"Выберите фрагмент из списка.",12,MUTED)
	else:
		selected_part=clampi(selected_part,0,parts.size()-1)
		var part=parts[selected_part]
		draw_text(Rect2(r.position.x,r.position.y+42,r.size.x,31),part.file.payload.name,15,h.accent,true)
		draw_text(Rect2(r.position.x,r.position.y+78,r.size.x,30),part.file.payload.author,13,MUTED)
		chip(Rect2(r.position.x,r.position.y+123,r.size.x,35),"partEdit","Параметры","pen",0,"",13,selected_part)
		chip(Rect2(r.position.x,r.position.y+170,r.size.x,35),"dropCurrent","Убрать","trash",5,"",13,selected_part)
		var n=maxi(1,int(area.size.y/62))
		h.assembly_scroll=clampi(h.assembly_scroll,0,maxi(0,parts.size()-n))
		for i in mini(parts.size(),n):
			var j=i+h.assembly_scroll
			var p=parts[j]
			var rr=Rect2(area.position.x,area.position.y+62*i,area.size.x,54)
			h.box(rr,SEL if j==selected_part else FIELD,8,h.accent if j==selected_part else LINE)
			draw_text(Rect2(rr.position.x+12,rr.position.y,rr.size.x-30,27),p.file.payload.name+"  ·  "+p.file.payload.author,13,FG,true)
			draw_text(Rect2(rr.position.x+12,rr.position.y+24,rr.size.x-30,26),h.stamp(p.at)+"    →    "+h.stamp(p.at+p.end-p.start),13,EV,false,false,mono)
			h.hit(rr,"partRow"+str(j),j)
	draw_text(Rect2(c.position.x,area.end.y+28,c.size.x,27),"Проверка сборки",14,FG,true)
	draw_text(Rect2(c.position.x,area.end.y+60,c.size.x,23),"Ожидаю части" if not parts else "Проверка сетки и пересечений при объединении",12,MUTED)
	chip(Rect2(c.position.x,area.end.y+92,c.size.x,34),"merge","Объединить и открыть в редакторе","",1 if parts else 4)

var fit_restore=[]
var bar_grab=0.0
var prior_pick=""
var pick_ms=0

func reset():
	fit_restore.clear()
	thumb_revision=-1
	query=""
	prior_pick=""
	h.list_scroll=0

func editing():
	var focused=h.get_viewport().gui_get_focus_owner()
	return focused and focused.get_parent()==nodes

func width_for(side):
	if widths.has(side): return widths[side]
	return h.profile()[side]

func object_cursor(hit,p):
	var o=hit.value
	if Core.can_stretch(o):
		var loc=h.axis(p-h.plot.position)-(o.time-h.offset)*h.zoom
		var total=Core.length_of(o)*h.zoom
		var grip=minf(13,maxf(6,total*0.34))
		if (absf(loc-total*0.5)>4 if total<21 else minf(loc,total-loc)<=grip):
			return Control.CURSOR_VSIZE if h.vertical else Control.CURSOR_HSIZE
	return Control.CURSOR_MOVE

func start_drag(g,p,shift):
	if h.page=="builder" and not h.compact and h.edit_variant=="wide" and (g.id.begins_with("tile") or g.id.begins_with("node")) and g.value!=3:
		g.id="swapPanel"
		layout_choice=g.value
		h.queue_redraw()
		return true
	if g.id=="plot" and h.multi:
		g.id="boxSelect"
		g.extend=shift
		return true
	if g.id=="widthBar": h.ui_checkpoint()
	if g.id=="mapScroll":
		var a=(p.x-g.r.position.x)/g.r.size.x*h.duration-h.offset
		bar_grab=a if a>=0 and a<=h.span() else h.span()*0.5
	return move_drag(g,p)

func move_drag(g,p,ctrl=false):
	if h.drag_ready and g.id.begins_with("pick") and not h.sidebar.has_point(p):
		if h.sidebar.has_point(h.gesture_start): h.list_scroll=int(h.before_drag)
		g.id="paletteDrag"
	if g.id=="paletteDrag":
		g.exact=ctrl
		h.queue_redraw()
		return true
	if g.id not in ["swapPanel","boxSelect","mapScroll","zoomBar","widthBar","volBar"]: return false
	var frac=clampf((p.x-g.r.position.x-7)/maxf(1,g.r.size.x-14),0,1)
	match g.id:
		"mapScroll":
			h.pan_to(clampf((p.x-g.r.position.x)/g.r.size.x*h.duration-bar_grab,0,maxf(0,h.duration-h.span())))
		"zoomBar":
			fit_restore.clear()
			h.magnify((22+478*frac)/h.zoom,clampf(h.time,h.offset,h.offset+h.span()))
		"volBar":
			h.volume=frac
			h.audio.volume_db=linear_to_db(frac)
		"widthBar":
			h.prefs[h.edit_variant]["left" if side_key(layout_choice)=="palette" else "right"]=roundf(150+270*frac)
	h.queue_redraw()
	return true

func stop_drag(g,p):
	match g.id:
		"paletteDrag":
			prior_pick=""
			if h.plot.has_point(p):
				h.pick(g.value)
				h.place_on_row(g.value,p,g.exact)
		"swapPanel":
			var to=drop_slot(p)
			if h.drag_ready and to>=0 and to!=g.value:
				h.ui_checkpoint()
				var slots=h.prefs.wide.get("slots",DEFAULT_SLOTS).duplicate()
				var a=slots.find(g.value)
				var b=slots.find(to)
				slots[a]=to
				slots[b]=g.value
				h.prefs.wide.slots=slots
				h.save_prefs()
		"volBar","widthBar": h.save_prefs()
		"mapScroll","zoomBar": pass
		"boxSelect":
			if not g.extend: h.doc.chosen.clear()
			if h.drag_ready:
				var rect=Rect2(h.gesture_start,p-h.gesture_start).abs().intersection(h.plot)
				for item in h.targets:
					if item.id=="object" and item.r.intersects(rect) and h.doc.index_of(item.value)<0:
						h.doc.chosen.append(item.value)
		_: return false
	h.queue_redraw()
	return true

func context_menu(pos,hit):
	if h.fixed_layout and not h.board.working:
		if hit.get("id","") not in ["object","marker","plot","ruler"]: return false
		if h.can_show_actions():
			h.dragging={}
			h.timeline_actions.open_at(hit,pos)
		return true
	if h.page!="editor" or h.preview_large or hit.get("id","") not in ["object","plot","ruler"]: return false
	var t=h.at(pos)
	var picked=hit.id=="object"
	if picked:
		if h.doc.index_of(hit.value)<0: h.doc.select(hit.value)
		t=hit.value.time
	h.seek_to(t,false)
	h.sheet(("Выделено   "+str(h.doc.chosen.size())+"    ·    " if picked else "")+h.stamp(t))
	if picked:
		h.menu("Свойства",h.inspect_form)
		h.menu("Копировать",h.doc.copy_selection)
		h.menu("Дублировать",h.duplicate_selected)
		h.menu("Удалить",h.doc.remove)
		for other in h.targets:
			if other.id=="object" and other.r.has_point(pos) and not is_same(other.value,hit.value):
				h.menu("Выбрать   ·   "+h.note_name(other.value.type)+"   "+h.stamp(other.value.time),select_object.bind(other.value))
	elif hit.id=="plot":
		var idx=h.row_kind(h.row_at(pos))
		var k=h.lane_name(idx)
		h.menu("Добавить   ·   "+h.note_name(k),h.place_on_row.bind(k,pos,false))
	h.menu("Вставить",h.doc.paste.bind(t))
	h.menu("Смена BPM",add_tempo)
	h.menu("Палитра",h.palette_menu)
	h.menu("Ряды событий и FX",h.rows_menu)
	h.queue_redraw()
	return true

func add_tempo(at_time=null):
	var pts=h.doc.points()
	var t=h.time if at_time==null else at_time
	var step=60.0/h.doc.segment(t).bpm
	if t<=pts[0].time: t=pts[0].time+step
	for pt in pts:
		if absf(pt.time-t)<0.000001: t+=step
	var point={"time":t,"bpm":h.doc.segment(t).bpm}
	pts.append(point)
	pts.sort_custom(Core.earlier)
	h.tempo_form(pts,pts.find(point))

func action(id,v):
	match id:
		"fitAll":
			if fit_restore and is_equal_approx(h.zoom,fit_restore[2]):
				h.zoom=fit_restore[0]
				h.pan_to(fit_restore[1])
				fit_restore.clear()
			else:
				fit_restore=[h.zoom,h.offset,minf(820,h.plot.size.x/h.duration)]
				h.zoom=fit_restore[2]
				h.pan_to(0)
		"addBpm": add_tempo()
		"changeDirection": h.palette_menu(true)
		"addCursor": h.action("quick",h.brush if h.brush in Core.DIRECTIONS else "UP")
		"switchNode": h.ui_toggle(v)
		"layoutSave","layoutOpen": h.file_dialog(id)
		"resetLayout":
			h.ui_checkpoint()
			h.prefs[h.edit_variant]=(h.MOBILE_DEFAULT if h.edit_variant=="compact" else h.PALETTE_DEFAULT).duplicate()
			h.save_prefs()
		"newAssembly":
			if h.assembly.parts:
				h.confirm("Новая сборка","Убрать все части из сборки? Файлы останутся на диске.",func():
					h.assembly=h.Assembly.new()
					selected_part=0
					h.queue_redraw()
				,"Новая сборка")
		"openAssembly": h.file_dialog("partOpen")
		"arrange":
			var at=0.0
			for part in h.assembly.parts:
				part.at=at
				at+=part.end-part.start
		"generate": generator()
		"sync": sync_grid()
		"autoBpm": suggest_tempo()
		_:
			if id.begins_with("node") or (id.begins_with("tile") and id!="tile"):
				layout_choice=v
				h.ui_selected="roll" if v==3 else ("palette" if v<3 else "preview")
			elif id.begins_with("swatch"):
				h.ui_checkpoint()
				h.prefs.theme=v
				h.save_prefs()
			elif id.begins_with("partRow"): selected_part=v
			elif id.begins_with("pick"):
				var now=Time.get_ticks_msec()
				h.pick(v)
				if prior_pick==v and now-pick_ms<390:
					prior_pick=""
					if not h.doc.add(v,h.time): h.notify(h.doc.message)
				else:
					prior_pick=v
					pick_ms=now
			else: return false
	return true

func sync_grid():
	h.sheet("Синхронизация сетки",func():
		var pts=h.doc.points()
		pts[0].time=h.num("first")
		if not h.doc.tempo(pts): return h.warn("Начало сетки должно быть до следующей точки BPM.")
		return true
	,"Применить")
	h.entry("first","Первая доля, с",h.doc.data.gridOffset)
	h.native_button(h.form_stack,"Установить по курсору    ·    "+h.stamp(h.time),func(): h.fields.first.text=str(snappedf(h.time,0.000001)))
	h.menu("Ритм и привязка",h.rhythm)
	h.info("Меняется только начало сетки. Позиции нот и следующих точек темпа сохранятся.")

func fill_selection():
	if h.doc.fill_selected_gaps()>0:
		h.hand=false
		h.multi=true
	h.notify(h.doc.message)

func generator():
	h.sheet("Генератор нот",func():
		var a=h.num("a")
		var b=h.num("b")
		var step=h.num("step")
		if not (a>=0 and b>a and b<=h.duration+0.001 and step>=0.0625 and step<=64):
			return h.warn("Проверьте границы и шаг от 0,0625 до 64 долей.")
		var d=h.doc
		var first=ceil(d.beat_at(a)/step-0.000001)*step
		var count=ceili((d.beat_at(b)-first)/step-0.000001)
		if count<1 or count>5000: return h.warn("Выберите диапазон от 1 до 5000 позиций.")
		var occupied={}
		for n in d.data.notes: occupied[roundi(n.time*1000000)]=true
		var notes=d.data.notes.duplicate()
		for i in count:
			var t=d.time_at(first+i*step)
			if t<0 or occupied.has(roundi(t*1000000)): continue
			var k=["LEFT","UP","RIGHT","DOWN"][i%4]
			if d.rules.has("note.add"): k=Core.reflected(k,d.rules["note.add"])
			notes.append({"time":t,"type":k})
		if notes.size()==d.data.notes.size(): return h.warn("Все позиции уже заняты.")
		return d.replace_tracks(notes,d.data.events)
	,"Добавить")
	h.info("Цикл ← ↑ → ↓ по карте темпа. Занятые позиции пропускаются.")
	h.menu("По частотам и атакам",h.attack_form)
	h.menu("Записать тапами",h.start_take)
	if not h.compact and not OS.has_feature("mobile"):
		h.menu("Заполнить паузы в выделении · от 3 нот",fill_selection)
	h.entry("a","От, с",snappedf(h.time,0.000001))
	h.entry("b","До, с",snappedf(h.duration,0.000001))
	h.entry("step","Шаг в долях",1.0)

func suggest_tempo():
	if h.wave.size()<120 or h.duration<3:
		h.notify("Нужна загруженная песня от трёх секунд")
		return
	var peaks=h.wave
	var dt=minf(900,h.duration)/peaks.size()
	var rise=PackedFloat32Array([0.0])
	for i in range(1,peaks.size()): rise.append(maxf(0,peaks[i]-peaks[i-1]))
	var score=0.0
	var best=0
	for lag in range(maxi(1,roundi(60/(200*dt))),roundi(60/(65*dt))+1):
		var s=0.0
		for i in range(lag,rise.size()): s+=rise[i]*rise[i-lag]
		if s>score:
			score=s
			best=lag
	if best==0 or dt>0.12:
		h.notify("Не удалось оценить BPM. Укажите темп вручную.")
		h.tempo_form()
		return
	var estimate=roundi(60.0/(dt*best))
	h.confirm("Авто BPM   ·   ≈ "+str(estimate),"Заменить начальный темп на "+str(estimate)+" BPM? Проверьте результат на слух. Остальные точки и ноты сохранятся.",func():
		var pts=h.doc.points()
		pts[0].bpm=estimate
		h.doc.tempo(pts)
	,"Применить")

const DEFAULT_SLOTS=[0,1,2,4,5]
const TYPES=["project","audio","notes","timeline","inspector","library"]

func panel(i,r):
	var min_height=[132,116,125,0,135,208][i]
	if r.size.y<min_height:
		card(r)
		var id=["project","audio","palette","","inspect","palette"][i]
		chip(Rect2(r.position.x+10,r.get_center().y-17,r.size.x-20,34),id,panel_names[i],panel_icons[i])
		return
	match int(i):
		0: project(r)
		1: audio(r)
		2: arrows(r)
		4: inspector(r)
		5: palette(r)

func drop_slot(p):
	var target=h.target(p)
	var id=target.get("id","")
	if (id.begins_with("tile") or id.begins_with("node")) and target.value!=3: return target.value
	return -1

func side_key(i):
	if i==3: return "vertical"
	if h.edit_variant=="compact": return "palette"
	return "palette" if h.prefs.wide.get("slots",DEFAULT_SLOTS).find(i)<3 else "preview"

func valid_slots(slots):
	if not slots is Array or slots.size()!=5: return false
	for i in DEFAULT_SLOTS:
		if not slots.has(i): return false
	return true

func export_columns(profile,roll):
	var slots=profile.get("slots",DEFAULT_SLOTS)
	var result=[roll]
	for i in 2:
		var k=["left","right"][i]
		if not profile[["palette","preview"][i]]: continue
		var cells=[]
		for j in (3 if i==0 else 2):
			var kind=TYPES[slots[j+3*i]]
			cells.append({"id":kind,"type":kind,"size":[[38,33,29],[37,63]][i][j],"style":{}})
		var group={"id":"studio_"+k,"type":"group","axis":"col","size":profile[k],"style":{},"children":cells}
		if i==0: result.push_front(group)
		else: result.append(group)
	return result

func restore_columns(tree,p):
	var slots=[-1,-1,-1,-1,-1]
	var seen_roll=false
	var left=false
	var right=false
	var mirrored=false
	for node in tree.children:
		if node.get("type") in ["timeline","module"]:
			seen_roll=true
		elif node.get("type")=="group" and node.get("id") in ["studio_left","studio_right"]:
			var first=node.id=="studio_left"
			if node.children.size()!=(3 if first else 2): return false
			for i in node.children.size():
				var kind=TYPES.find(node.children[i].get("type"))
				if kind not in DEFAULT_SLOTS or slots.has(kind): return false
				slots[i+(0 if first else 3)]=kind
			if first:
				left=true
				p.left=clampf(node.size,150,420)
			else:
				right=true
				p.right=clampf(node.size,150,420)
			mirrored=seen_roll==first
		else: return false
	if not seen_roll: return false
	for i in DEFAULT_SLOTS:
		if not slots.has(i): slots[slots.find(-1)]=i
	p.slots=slots
	p.mirror=mirrored
	p.palette=left
	p.preview=right
	return true

func select_object(obj):
	h.doc.select(obj)
	h.queue_redraw()
