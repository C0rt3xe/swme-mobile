extends RefCounted
const Core=preload("res://studio/core.gd")
const Files=preload("res://studio/files.gd")
const TYPES={"project":"Проект","audio":"Аудио","notes":"Стрелки","inspector":"Инспектор","timeline":"Таймлайн","library":"Палитра","event":"События","fx":"Эффекты","module":"Модуль","command":"Команда","action":"Кнопка","preview":"Превью","readout":"Показатель","field":"Поле","control":"Регулятор","group":"Группа","picture":"Изображение","text":"Подпись"}
const ACTIONS={"files":"Файлы","preview":"Превью","export":"Экспорт","validate":"Проверить","snap":"Сетка","play":"Пуск","settings":"Настройки","modules":"Модули","start":"В начало","assembly":"Сборка"}
const LOCAL="user://studio-layouts.json"
var h
var ui={}
var presets={}
var error=""
var selection=""
var past=[]
var future=[]
var boxes={}
var parts={}
var parents={}
var count=0
var total_modules=0
var tool_scroll=0
var serial=0
var drag={}
var active_state="normal"
var mode="wide"
var working=false
var last=""
var images={}
var top=0
var focus_panel=""
var stage=Rect2()
var highlight=Rect2()
var serial_id=0
var original={}
var test_view=false
var zoom=1.0
var marked=[]
var many=false
var widths={"compact":400.0,"wide":0.0}
var cache_fonts={}
var focus_id=""
var pending_image=false
var slider={}
var old_mode=""
const BINDINGS={"field":["title","artist","difficulty","bpm","gridOffset","noteTravelTime"],"readout":["time","title","duration","tempo","selection","notes","events","artist","count","bpm","speed","volume","division"],"control":["volume","seek","speed","zoom","bpm","division"]}
const LIMITS={"pad":[0,80],"radius":[0,80],"width":[0,16],"opacity":[0,1],"font":[8,100],"gap":[0,80],"weight":[100,900],"spacing":[-3,16]}
const COMMANDS=["play","pause","undo","redo","seek","speed","grid","snapMode"]

func _init(app): h=app
func snapshot(): return {"ui":ui,"original":original,"mode":mode,"focus_panel":focus_panel,"past":past,"future":future,"selection":selection,"working":working}
func resume(v):
	clear_selection()
	test_view=false
	h.modules.stop_all()
	original=v.get("original",{})
	mode=v.get("mode",h.edit_variant)
	h.edit_variant=mode
	focus_panel=v.get("focus_panel","")
	ui=v.get("ui",{})
	past=v.get("past",[])
	future=v.get("future",[])
	selection=v.get("selection","")
	working=v.get("working",false)
	drag={}
	images.clear()
	h.accent=h.ACCENTS[int(h.prefs.theme)]
	h.vertical=h.profile().vertical
func use(layout):
	clear_selection()
	test_view=false
	ui=h.mobile_layout(layout) if h.fixed_layout else layout
	focus_panel=""
	original=ui.duplicate(true)
	past=[]
	future=[]
	h.modules.stop_all()
	working=true
	images.clear()
	selection=ui.wide.id
	mode="compact" if h.compact else "wide"
	h.edit_variant=mode
	h.queue_redraw()
func validate_node(n,ids,depth):
	count+=1
	if count>200 or depth>14 or not n is Dictionary or not n.get("type") in TYPES or not n.get("id") is String or n.id.is_empty() or n.id.length()>80 or ids.has(n.id): return false
	ids[n.id]=true
	if not Core.number(n.get("size")) or n.size<=0 or n.size>1000000 or not n.get("style",{}) is Dictionary: return false
	for k in ["label","action","bind","module","part","icon","asset","image","text","role"]:
		if n.has(k) and (not n[k] is String or n[k].length()>1024): return false
	for k in ["disabled","hideTitle"]:
		if n.has(k) and not n[k] is bool: return false
	if n.has("states"):
		if not n.states is Dictionary: return false
		for key in n.states:
			if not n.states[key] is Dictionary: return false
	if n.type=="group":
		if n.get("axis") not in ["row","col","free"] or not n.get("children") is Array: return false
		for child in n.children:
			if not validate_node(child,ids,depth+1): return false
	elif n.type=="module":
		total_modules+=1
		if not n.has("module") or total_modules>10: return false
	elif n.type=="command" and not command_ok(n.get("command")): return false
	if n.has("box"):
		if not n.box is Dictionary: return false
		for k in ["x","y","w","h"]:
			if not Core.number(n.box.get(k)) or n.box[k]<0 or n.box[k]>100: return false
	return true
func valid(layout):
	error="Нужен SWME.UI версии 2 с двумя корректными деревьями"
	if not layout is Dictionary or layout.get("format")!="SWME.UI" or layout.get("version")!=2 or not Core.number(layout.get("breakpoint",940)): return false
	for k in ["vars","settings","assets"]:
		if not layout.get(k,{}) is Dictionary: return false
	if not layout.get("dependencies",[]) is Array: return false
	for k in ["minimalChrome","hideBar"]:
		if layout.has(k) and not layout[k] is bool: return false
	for key in layout.get("vars",{}):
		if not layout.vars[key] is String or not Color.html_is_valid(layout.vars[key]): return false
	if layout.get("assets",{}).size()>64: return false
	for k in ["wide","compact"]:
		count=0
		total_modules=0
		if not validate_node(layout.get(k),{},0): return false
	error=""
	return true
func backup():
	past.append(ui.duplicate(true))
	if past.size()>36: past.pop_front()
	future.clear()
func undo(redo):
	clear_selection()
	images.clear()
	var src=future if redo else past
	var dst=past if redo else future
	if not src: return
	dst.append(ui)
	ui=src.pop_back()
	h.modules.stop_all()
	h.queue_redraw()
func col(style,key,fallback):
	var v=style.get(key)
	if v is String and v in ui.get("vars",{}): v=ui.vars[v]
	elif v is String and v in h.modules.DEFAULT: v=h.modules.DEFAULT[v]
	return Color.html(v) if v is String and Color.html_is_valid(v) else fallback
func num(style,key,default_value,minimum,maximum):
	return clampf(style[key],minimum,maximum) if Core.number(style.get(key)) else default_value
func title(n):
	if n.get("label",""): return n.label
	if n.type=="action": return ACTIONS.get(n.get("action",""),"Действие")
	if n.type=="module": return str(n.get("part",n.module))
	return TYPES[n.type]
func index(n,parent=null):
	parts[n.id]=n
	if parent!=null: parents[n.id]=parent
	if n.type=="group":
		for child in n.children: index(child,n)
func rebuild(root):
	parts.clear()
	parents.clear()
	boxes.clear()
	index(root)
	if selection not in parts: selection=root.id

func editor():
	var s=h.spectrum
	var m=h.modules
	var compact=(mode=="compact") if test_view else h.size.x<clampf(ui.get("breakpoint",940),320,3000)
	var root=ui.compact if compact else ui.wide
	rebuild(root)
	var theme=m.DEFAULT.duplicate()
	theme.accent="#"+h.ACCENTS[int(h.prefs.theme)].to_html(false)
	for key in theme: theme[key]="#"+col(root.get("style",{}),key,Color.html(theme[key])).to_html(false)
	m.token_theme=theme
	h.accent=Color.html(theme.accent)
	h.draw_rect(Rect2(Vector2.ZERO,h.size),Color.html(theme.bg))
	var w=h.size.x
	var slim=w<670 or h.slim
	var height=43 if slim else 50
	top=height
	var x=8
	var brand=m.active if m.active else "SWME"
	var logo=h.art.texture("phase" if brand=="studio.phase" else "swme")
	h.draw_texture_rect(logo,Rect2(x,(height-30)*0.5,30,30),false)
	if w>=740:
		var title_text=m.registry[m.active].name if m.active else "SWME"
		s.draw_text(Rect2(47,0,minf(186,w-594),height),title_text,16,h.accent,true)
	var tools=[["leaveUI","Выйти","back"],["undo","Отмена","undo"],["redo","","redo"],["builder","Интерфейс","layout"],["modules","Модули","modules"],["restoreUI","Откат","reset"],["settings","","settings"]]
	if test_view: tools[0]=["builder","Назад","back"]
	if slim: tools.remove_at(2)
	if h.fixed_layout:
		tools=tools.filter(func(a): return a[0]!="builder")
		if m.active=="studio.phase": tools.append(["more","","more"])
	var low=h.size.y<510 and h.modules.active=="studio.phase"
	if low: tools.push_front(["switchPanel","","stack"])
	var xx=w-7
	for j in range(tools.size()-1,-1,-1):
		var a=tools[j]
		var ww=clampf((w-54)/tools.size(),35,57) if slim else ({"leaveUI":89,"undo":96,"redo":37,"builder":125,"modules":102,"restoreUI":83,"settings":38}.get(a[0],38))
		xx-=ww
		s.chip(Rect2(xx,(height-34)*0.5,ww-3,34),a[0],"" if slim else a[1],a[2],2 if a[0]=="builder" else 3,a[1],12)
	if h.module_name!="":
		h.box(Rect2(0,top,w,35),Color("382836"),0)
		s.draw_text(Rect2(10,top,w-145,35),"Core · "+h.module_name,12,h.PINK,true)
		s.chip(Rect2(w-130,top,122,33),"revoke","Отозвать","x",5)
		top+=35
	if not ui.get("hideBar",false) and not ui.get("minimalChrome",false):
		top=s.transport(top)
	h.stroke(0,top-1,w,top-1,Color.html(theme.border))
	if h.fixed_layout and h.draw_module_menu(top): return
	var margin=5 if slim else 10
	var rr=Rect2(margin,top+margin,w-margin*2,h.size.y-top-2*margin)
	h.designs.begin_phase(h,rr,compact)
	if low and parts.has("score") and parts.has("deck"):
		var cur=parts.get(focus_panel,parts.score)
		if rr.size.y>263:
			layout(parts.deck,Rect2(rr.position,Vector2(rr.size.x,56)),false,root.get("style",{}))
			rr.position.y+=62
			rr.size.y-=62
		layout(cur,rr,false,root.get("style",{}))
	else: layout(root,rr,false,root.get("style",{}))
func layout(n,r,editing,style):
	if r.size.x<6 or r.size.y<6: return
	var s=h.spectrum
	var merged=style.merged(n.get("style",{}),true)
	var id=n.id
	if not editing and h.modules.active=="studio.phase" and n.type in ["module","action"]:
		r=h.designs.phase_part(id,r)
	boxes[id]=r
	if n.type=="group":
		var row=n.axis=="row"
		var main=r.size.x if row else r.size.y
		var gap=minf(num(merged,"gap",7 if h.compact else 10,0,80),main*0.35/maxi(1,n.children.size()))
		var start=0.0
		var total=0.0
		for v in n.children: total+=v.size
		var i=0
		for child in n.children:
			var length=child.size*(main-gap*(n.children.size()-1))/total
			var rr=Rect2(r.position+(Vector2(start,0) if row else Vector2(0,start)),Vector2(length,r.size.y) if row else Vector2(r.size.x,length))
			if n.axis=="free":
				var b=child.get("box",{"x":i*8%58,"y":i*8%56,"w":40,"h":38})
				rr=Rect2(r.position+r.size*Vector2(b.x,b.y)/100,r.size*Vector2(b.w,b.h)/100).intersection(r)
			elif i>0 and editing:
				var split=Rect2(rr.position-(Vector2(gap,0) if row else Vector2(0,gap)),Vector2(gap,rr.size.y) if row else Vector2(rr.size.x,gap))
				h.hit(split,"treeSplit",{"a":n.children[i-1].id,"b":child.id,"row":row,"scale":total/maxf(1,main-gap*(n.children.size()-1))})
				var d=Vector2(1.6,minf(29,split.size.y)) if row else Vector2(minf(29,split.size.x),1.6)
				h.draw_rect(Rect2(split.get_center()-d/2,d),h.accent if h.hover=="treeSplit" else s.LINE)
			layout(child,rr,editing,merged)
			start+=length+gap
			i+=1
		if editing and (selection==id or id in marked): h.draw_rect(r.grow(2),h.accent,false,1.5)
		return
	if editing:
		var chosen=selection==id or id in marked
		h.box(r,col(merged,"surface",s.SURF),9,h.accent if chosen else s.LINE)
		var m=r.get_center()
		if r.size.y>58: h.art.draw({"score":"wave","deck":"play","scope":"radar","edit":"roll"}.get(n.get("part",""),"modules") if n.type=="module" else glyph(n),m-Vector2(0,11),21,h.accent if chosen else s.MUTED)
		s.draw_text(Rect2(r.position.x+3,m.y+(0 if r.size.y>58 else -11),r.size.x-6,22),title(n),12,col(merged,"text",s.FG),true,true)
		h.hit(r,"treeTile",id,title(n))
		if chosen and parents.has(id) and parents[id].axis=="free" and minf(r.size.x,r.size.y)>25:
			var grip=Rect2(r.end-Vector2(22,22),Vector2(22,22))
			h.box(grip.grow(-4),h.accent,4)
			h.hit(grip,"freeSize",id,"Размер")
		return
	var state="disabled" if n.get("disabled",false) else ("pressed" if h.dragging.get("id")=="ui-"+id else ("hover" if h.hover=="ui-"+id else "normal"))
	if state=="normal":
		if n.get("action")=="play" and h.playing or n.get("action")=="snap" and h.doc.snapping: state="selected"
		elif focus_id==id: state="focus"
	merged.merge(n.get("states",{}).get(state,{}),true)
	var base=col(merged,"surface",s.SURF)
	var fg=col(merged,"text",s.FG)
	var bg=col(merged,"elevated",s.FIELD)
	var edge=col(merged,"border",s.LINE)
	var radius=num(merged,"radius",16 if n.type=="action" else 10,0,60)
	var pad=minf(num(merged,"pad",0,0,40),minf(r.size.x,r.size.y)*0.3)
	var fs=num(merged,"font",13,8,52)
	var alpha=num(merged,"opacity",1.0,0,1)
	for color_name in ["surface","text","elevated","border"]:
		match color_name:
			"surface": base.a*=alpha
			"text": fg.a*=alpha
			"elevated": bg.a*=alpha
			"border": edge.a*=alpha
	var line=minf(num(merged,"width",1,0,16),minf(r.size.x,r.size.y)*0.45)
	if line>0: h.box(r,edge,radius)
	h.box(r.grow(-line),base,maxf(radius-line,0))
	var rr=r.grow(-pad)
	if state=="disabled":
		s.draw_text(rr,title(n),12,s.MUTED,true,true)
		return
	match n.type:
		"module": h.modules.draw(n,rr.grow(-1))
		"timeline":
			if rr.size.y>145 and rr.size.x>180:
				h.vertical=false
				s.timeline(rr)
			else: s.draw_text(rr,"Расширьте таймлайн",11,s.MUTED,false,true)
		"preview":
			var hh=minf(rr.size.x*16/9,rr.size.y)
			var v=Vector2(hh*9/16,hh)
			h.preview_rect=Rect2(rr.get_center()-v*0.5,v)
			h.hit(rr,"preview")
		"project","audio","library","notes","inspector","event","fx":
			if rr.size.x<160 or (n.type in ["event","fx"] and rr.size.y<230):
				s.chip(rr,"ui-"+id,title(n),"",0)
			else:
				var which=["project","audio","notes","timeline","inspector","library"].find(n.type)
				if which<0:
					var old=h.tab_fx
					h.tab_fx=n.type=="fx"
					s.palette(rr)
					h.tab_fx=old
				else: s.panel(which,rr)
		"field":
			var key={"difficulty":"diff","gridOffset":"offset","noteTravelTime":"travel"}.get(n.get("bind"),n.get("bind","title"))
			if key in ["title","artist","diff","travel","bpm","offset"] and rr.size.y>=29:
				var value=h.doc.data.get({"offset":"gridOffset","travel":"noteTravelTime"}.get(key,key),h.doc.meta.get("difficulty",5))
				s.field(key,Rect2(rr.position.x+5,rr.get_center().y-14,rr.size.x-10,28),value)
		"readout","text":
			var value=n.get("text",title(n))
			if n.get("image","") and rr.size.x>55:
				picture(n,Rect2(rr.position.x+3,rr.get_center().y-11,22,22))
				rr.position.x+=28
				rr.size.x-=28
			if n.type=="readout": value=readout(n.get("bind","time"))
			caption(rr,value,fs,fg,merged)
		"picture": picture(n,rr)
		"control": range_widget(n,rr,merged,fg)
		_:
			var label=title(n)
			if n.get("hideTitle",false) and n.get("image",""): label=""
			if state=="hover" and not n.get("states",{}).get("hover",{}).has("elevated"): bg=col(merged,"hover",s.HOVER)
			if state=="pressed": bg=bg.lightened(0.17)
			h.box(rr.grow(-line),bg,maxf(radius-line,0))
			var icon=glyph(n)
			var center=rr.get_center()
			var vertical=rr.size.y>55 and rr.size.x<120
			var width=s.bold.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,int(fs)).x
			if rr.size.x<width+30 and not vertical and n.type=="action": label=""
			if label and (n.type!="action" or vertical or rr.size.x<width+30):
				if vertical and n.type=="action": h.art.draw(icon,center-Vector2(0,11),20,fg)
				s.draw_text(rr if not (vertical and n.type=="action") else Rect2(rr.position.x,center.y,rr.size.x,23),label,fs,fg,true,true)
			elif label:
				h.art.draw(icon,center-Vector2(width*0.5+3,0),18,fg)
				s.draw_text(Rect2(rr.position.x+21,rr.position.y,rr.size.x-21,rr.size.y),label,fs,fg,true,true)
			elif n.get("image",""): picture(n,rr.grow(-3))
			else: h.art.draw(icon,center,20,fg)
			h.hit(rr,"ui-"+id,id,title(n))
func glyph(n):
	return n.get("icon",{"audio":"wave","timeline":"roll","project":"folder","notes":"music","inspector":"inspect","library":"stack","preview":"screen"}.get(n.type,"layout"))
func readout(key):
	return str({"notes":h.doc.data.notes.size(),"events":h.doc.data.events.size(),"selection":h.doc.chosen.size(),"tempo":str(h.doc.segment(h.time).bpm)+" BPM","time":h.stamp(h.time),"duration":h.stamp(h.duration),"title":h.doc.data.title,"artist":h.doc.data.artist,"bpm":str(h.doc.segment(h.time).bpm)+" BPM","speed":str(h.rate)+"×","volume":str(roundi(h.volume*100))+"%","division":"1/"+str(h.doc.division),"count":h.doc.data.notes.size()}.get(key,key))
func widget(id):
	focus_id=id
	if id not in parts: return
	var n=parts[id]
	if n.get("disabled",false): return
	match n.type:
		"action":
			if n.get("action") in ACTIONS: h.action({"snap":"grid","validate":"report"}.get(n.action,n.action))
		"command":
			var caps=["playback","grid"]
			if h.modules.active: caps=h.modules.registry[h.modules.active].capabilities
			if command_ok(n.command):
				h.modules.command(n.command,caps,h.doc.revision)
		"control":
			h.action({"speed":"rate","volume":"settings","division":"division","bpm":"tempo","time":"start"}.get(n.get("bind"),"rate"))
		_: h.action({"audio":"audio","project":"project","inspector":"inspect"}.get(n.type,"palette"))
func picture(n,rr):
	var key=n.get("image",n.get("asset",""))
	if not images.has(key) and ui.get("assets",{}).has(key):
		var src=ui.assets[key]
		if src is Dictionary: src=src.get("src",src.get("data",""))
		if src is String and src.get_slice(",",0) in ["data:image/png;base64","data:image/jpeg;base64","data:image/webp;base64"] and src.length()<1400000:
			var bytes=Marshalls.base64_to_raw(src.get_slice(",",1))
			var texture=decode_image(bytes)
			if texture: images[key]=texture
	if key in images:
		var tex=images[key]
		var v=tex.get_size()
		v*=minf(rr.size.x/v.x,rr.size.y/v.y)
		h.draw_texture_rect(tex,Rect2(rr.get_center()-v*0.5,v),false)
	else: h.spectrum.draw_text(rr,"Изображение",12,h.DIM,false,true)

func restore():
	if h.test_mode or not FileAccess.file_exists(LOCAL): return
	var saved=Files.parse_json(Files.read_bytes(LOCAL,12000000))
	if saved is Dictionary:
		for k in saved:
			if valid(saved[k]): presets[k]=saved[k]
func save_local():
	if not h.test_mode: Files.save_text(LOCAL,JSON.stringify(presets))
func enter():
	if h.fixed_layout: return
	if not working:
		var native=h.layout_file()
		native.compact={"type":"group","axis":"col","id":"stack","size":1,"style":{},"children":[{"type":"timeline","id":"roll","size":70,"style":{}},{"type":"group","id":"panels","axis":"row","size":30,"style":{},"children":[{"type":"inspector","id":"inspector","size":1,"style":{}},{"type":"audio","id":"audio","size":1,"style":{}}]}]}
		use(native)
	h.page="builder"
	h.queue_redraw()

func builder(body):
	var s=h.spectrum
	mode=h.edit_variant
	if old_mode!=mode:
		old_mode=mode
		clear_selection()
	var root=ui[mode]
	rebuild(root)
	var wide=not h.compact
	var side=clampf(body.size.x*0.18,187,268) if wide else 0
	var c=body
	if wide:
		var l=Rect2(body.position,Vector2(side,body.size.y))
		var right=Rect2(body.end.x-side,body.position.y,side,body.size.y)
		s.card(l)
		s.card(right)
		c=Rect2(l.end.x+10,body.position.y,body.size.x-side*2-20,body.size.y)
		var x=l.position.x+12
		var y=l.position.y+12
		var w=side-24
		s.draw_text(Rect2(x,y,w-44,34),"Компоненты",15,s.FG,true)
		s.chip(Rect2(x+w-32,y,32,32),"addNode","","plus",2,"Добавить")
		y+=43
		var rows=maxi(1,floori((l.end.y-y-102)/32))
		tool_scroll=clampi(tool_scroll,0,maxi(0,parts.size()-rows))
		for i in range(tool_scroll,mini(parts.size(),tool_scroll+rows)):
			var item=parts.values()[i]
			var depth=0
			var tmp=item
			while parents.has(tmp.id):
				tmp=parents[tmp.id]
				depth+=1
			var xx=x+mini(54,depth*11)
			var r=Rect2(x,y,w,30)
			if selection==item.id or item.id in marked: h.box(r,s.SEL,7)
			var fg=h.accent if selection==item.id or item.id in marked else s.FG
			h.art.draw("stack" if item.type=="group" else glyph(item),Vector2(xx+12,y+15),15,fg)
			s.draw_text(Rect2(xx+26,y,x+w-xx-3,30),title(item),12,fg)
			h.hit(r,"treeItem",item.id,title(item))
			y+=32
		for i in 2:
			s.chip(Rect2(x,l.end.y-91+i*42,w,34),["addNode","nodeOps"][i],["Добавить","Группа · "+str(marked.size()) if marked else "Сгруппировать…"][i],["plus","stack"][i],0,"",12)
		x=right.position.x+13
		w=side-26
		y=right.position.y+13
		var node=parts[selection]
		s.draw_text(Rect2(x,y,w,26),"Свойства",15,s.FG,true)
		s.draw_text(Rect2(x,y+37,w,26),title(node),14,h.accent,true)
		s.draw_text(Rect2(x,y+64,w,24),node.id,11,s.MUTED)
		var actions=[["editNode","Параметры","settings"],["changeStyle","Оформление","pen"],["nodeOps","Положение","roll"],["cloneNode","Копия","multi"],["deleteNode","Убрать","trash"]]
		for i in actions.size():
			var a=actions[i]
			s.chip(Rect2(x,y+111+i*44,w,35),a[0],a[1],a[2],5 if i==4 else 0,"",12)
		if right.size.y>=445:
			h.stroke(x,y+346,x+w,y+346,s.LINE)
			s.draw_text(Rect2(x,y+359,w,21),"Цветовая схема",12,s.MUTED)
			for i in 4:
				var r=Rect2(x+i*40,y+390,31,29)
				h.box(r,h.ACCENTS[i],7)
				h.hit(r,"treeAccent",i)
	s.card(c)
	var inset=14 if wide else 7
	var x=c.position.x+inset
	var y=c.position.y+inset
	var w=c.size.x-inset*2
	var bottom=c.end.y-inset
	if w>585: s.draw_text(Rect2(x,y,200,36),"Конструктор",18,s.FG,true)
	var xx=x+w
	for a in [["editor","Готово","check",92],["variant","Широкий" if mode=="wide" else "Компактный","",116],["uiRedo","","redo",34],["uiUndo","","undo",34]]:
		var ww=a[3] if wide else (75 if a[0]=="editor" else (112 if a[0]=="variant" else 33))
		xx-=ww
		s.chip(Rect2(xx,y,ww,35),a[0],a[1],a[2] if wide or not a[1] else "",1 if a[0]=="editor" else 0,"",12)
		xx-=6
	if w>562: s.chip(Rect2(xx-86,y,80,35),"testUI","Тест","screen",2,"",12)
	var tools=[["layers","Слои"],["position","Позиция"],["props","Свойства"],["layout","Макет"]] if not wide else [["layout","Пресеты"],["savePreset","Сохранить"],["layoutSave","↓ .swui"],["layoutOpen","Импорт"],["restoreUI","Сброс"]]
	var step=w/tools.size()
	for i in tools.size():
		var item=tools[i]
		s.chip(Rect2(x+i*step,bottom-39,step-4,39),item[0],item[1],"",0,"",11 if step<88 else 12)
	var area=Rect2(x,y+45,w,bottom-y-94)
	h.box(area,s.DARK,9,s.LINE)
	stage=area.grow(-9)
	if widths[mode]>0 and stage.size.x>widths[mode]:
		stage=Rect2(stage.get_center().x-widths[mode]/2,stage.position.y,widths[mode],stage.size.y)
	if stage.has_area():
		layout(root,stage,true,{})
		if not root.get("children",[1]): s.chip(stage.grow(-6),"addNode","Добавить компонент","plus",2)
		if drag and h.drag_ready and drag.kind=="move":
			var dst=destination(h.pointer)
			if dst: h.box(highlight,Color(h.accent,0.22),6,h.accent)

func destination(p):
	highlight=Rect2()
	if not stage.grow(8).has_point(p): return []
	var id=ui[mode].id
	var rr=stage
	if stage.grow(-6).has_point(p):
		for key in boxes:
			if boxes[key].grow(2).has_point(p):
				id=key
				rr=boxes[key]
	if id==selection or contains(parts[selection],id): return []
	var distances=[p.x-rr.position.x,rr.end.x-p.x,p.y-rr.position.y,rr.end.y-p.y]
	var index=distances.find(distances.min())
	if distances.min()>minf(36,minf(rr.size.x,rr.size.y)*0.25):
		index=4
	highlight=rr
	match index:
		0: highlight.size.x=5
		1:
			highlight.position.x=rr.end.x-5
			highlight.size.x=5
		2: highlight.size.y=5
		3:
			highlight.position.y=rr.end.y-5
			highlight.size.y=5
	return [id,index]

func contains(node,id):
	if node.id==id: return true
	if node.type=="group":
		for child in node.children:
			if contains(child,id): return true
	return false
func key():
	serial+=1
	var id="u"+str(Time.get_ticks_usec())+"_"+str(serial)
	while parts.has(id): id+="n"
	return id
func fresh(type):
	return {"type":type,"id":key(),"size":1.0,"style":{}}
func empty_group(axis):
	var n=fresh("group")
	n.axis=axis
	n.children=[]
	return n
func detach(id):
	if id not in parents: return
	var group=parents[id]
	group.children.erase(parts[id])
func prune(group):
	if group.type!="group": return
	for child in group.children.duplicate():
		if child.type=="group":
			prune(child)
			if not child.children: group.children.erase(child)
func replace_node(old,n):
	if old.id in parents:
		var row=parents[old.id].children
		row[row.find(old)]=n
	else: ui[mode]=n
func apply_edit():
	clear_selection()
	images.clear()
	if not valid(ui):
		if past: ui=past.pop_back()
		h.notify(error)
	h.modules.stop_all()
	rebuild(ui[mode])
	h.queue_redraw()
func relocate(target,edge):
	if target not in parts or selection not in parents or contains(parts[selection],target): return
	var node=parts[selection]
	var dst=parts[target]
	backup()
	if edge==4 and dst.type!="group" and target in parents and not contains(dst,selection):
		var row=parents[selection].children
		var to=parents[target].children
		var a=row.find(node)
		var b=to.find(dst)
		var weight=node.size
		node.size=dst.size
		dst.size=weight
		row[a]=dst
		to[b]=node
	else:
		detach(selection)
		if edge==4 and dst.type=="group":
			node.size=dst.children[0].size if dst.children else 1.0
			dst.children.append(node)
		else:
			var axis="row" if edge<2 else "col"
			var before=edge in [0,2]
			if parents.has(target) and parents[target].axis==axis:
				var row=parents[target].children
				node.size=dst.size
				row.insert(row.find(dst)+(0 if before else 1),node)
			else:
				var group=empty_group(axis)
				group.size=dst.size
				replace_node(dst,group)
				node.size=1
				dst.size=3 if target==ui[mode].id or dst.type=="group" else 1
				group.children=[node,dst] if before else [dst,node]
	prune(ui[mode])
	apply_edit()
func start(g,p,shift=false):
	if working and h.page=="editor" and g.id=="uiSlider":
		slider={"id":g.value,"area":g.r,"last":null}
		slide(p)
		return true
	if not working or h.page!="builder": return false
	if g.id=="treeSplit":
		var a=parts[g.value.a]
		var b=parts[g.value.b]
		drag={"kind":"split","initial":a.size,"total":a.size+b.size,"data":g.value,"started":false}
	elif g.id in ["treeTile","treeItem","freeSize"]:
		select_layer(g.value,shift or many)
		drag={"kind":"resize" if g.id=="freeSize" else ("select" if shift or many else "move")}
	else: return false
	h.queue_redraw()
	return true
func move(g,p):
	if slider:
		slide(p)
		return true
	if drag.get("kind")=="select": return true
	if not working or not drag or h.page!="builder": return false
	if drag.kind=="split":
		if not drag.started:
			backup()
			drag.started=true
		var d=drag.data
		var delta=p-h.gesture_start
		var a=clampf(drag.initial+(delta.x if d.row else delta.y)*d.scale,drag.total*0.05,drag.total*0.95)
		parts[d.a].size=a
		parts[d.b].size=drag.total-a
	elif parents.has(selection) and parents[selection].axis=="free":
		var parent=boxes[parents[selection].id]
		var n=parts[selection]
		if not drag.has("initial"):
			backup()
			drag.initial=n.get("box",{"x":0,"y":0,"w":40,"h":38}).duplicate()
		var b=drag.initial.duplicate()
		var delta=(p-h.gesture_start)*100/parent.size
		if drag.kind=="resize":
			b.w=clampf(b.w+delta.x,1,100-b.x)
			b.h=clampf(b.h+delta.y,1,100-b.y)
		else:
			b.x=clampf(b.x+delta.x,0,100-b.w)
			b.y=clampf(b.y+delta.y,0,100-b.h)
			drag.kind="free"
		n.box=b
	h.queue_redraw()
	return true
func stop(g,p):
	if slider:
		slide(p,true)
		slider={}
		return true
	if not working or not drag or h.page!="builder": return false
	if drag.kind=="move" and h.drag_ready:
		var dst=destination(p)
		if dst: relocate(dst[0],dst[1])
	drag={}
	h.queue_redraw()
	return true
func add(n):
	backup()
	var node=parts[selection]
	if node.type=="group":
		if node.children: n.size=node.children[-1].size
		node.children.append(n)
	elif selection in parents:
		var row=parents[selection].children
		n.size=node.size
		row.insert(row.find(node)+1,n)
	else:
		var g=empty_group("row")
		g.children=[node,n]
		ui[mode]=g
	selection=n.id
	apply_edit()
func unique(n):
	n.id=key()
	if n.type=="group":
		for child in n.children: unique(child)
func clone_node():
	var n=parts[selection].duplicate(true)
	unique(n)
	add(n)
func insert(type,k="",value=""):
	var n=fresh(type)
	if k: n[k]=value
	if type=="group":
		n=empty_group("col")
		var label=fresh("text")
		label.label="Новая группа"
		n.children=[label]
	if type=="text": n.label="Подпись"
	if type=="picture":
		pending_image=false
		h.file_dialog("image")
		return
	add(n)
func insert_module(id,part):
	var n=fresh("module")
	n.module=id
	if part: n.part=part
	n.hideTitle=true
	add(n)
func choices(type,keys,k):
	h.sheet(TYPES[type])
	for v in keys:
		h.menu(ACTIONS.get(v,str(v)),insert.bind(type,k,v))
func plus():
	h.sheet("Добавить компонент")
	h.menu("Кнопка",choices.bind("action",ACTIONS.keys(),"action"),true)
	h.menu("Команда",command_form)
	h.menu("Поле",choices.bind("field",["title","artist","difficulty","bpm","gridOffset","noteTravelTime"],"bind"))
	h.menu("Показатель",choices.bind("readout",BINDINGS.readout,"bind"))
	h.menu("Регулятор",choices.bind("control",BINDINGS.control,"bind"))
	for id in h.modules.registry:
		if not h.modules.available(id): continue
		var pkg=h.modules.registry[id]
		if not pkg.get("contributes",[]): h.menu(pkg.name,insert_module.bind(id,""))
		for part in pkg.get("contributes",[]): h.menu(str(part.get("name",part.id)),insert_module.bind(id,part.id))
	var row
	var i=0
	for k in TYPES:
		if k in ["control","module","action","command","field","readout"]: continue
		if i%2==0: row=h.stack(h.form_stack,true)
		h.menu(TYPES[k],insert.bind(k),false,row)
		i+=1
func remove():
	if not selection in parents:
		h.notify("Корень можно заменить новым макетом")
		return
	backup()
	detach(selection)
	selection=parents[selection].id
	prune(ui[mode])
	apply_edit()
func wrap(axis):
	if marked.size()>1:
		if selection not in parents: return
		var parent=parents[selection]
		var nodes=parent.children.filter(func(c): return c.id in marked)
		if nodes.size()!=marked.size(): return
		backup()
		var g=empty_group(axis)
		g.size=0.0
		var pos=parent.children.find(nodes[0])
		for child in nodes:
			parent.children.erase(child)
			g.size+=child.size
			if axis=="free": child.box={"x":g.children.size()*100.0/nodes.size(),"y":0,"w":100.0/nodes.size(),"h":100}
			g.children.append(child)
		parent.children.insert(pos,g)
		selection=g.id
		apply_edit()
		return
	backup()
	var n=parts[selection]
	var group=empty_group(axis)
	group.size=n.size
	replace_node(n,group)
	group.children=[n]
	if axis=="free": n.box={"x":3,"y":3,"w":94,"h":94}
	selection=group.id
	apply_edit()
func ungroup():
	var n=parts[selection]
	if n.type!="group" or not n.children: return
	if selection not in parents and n.children.size()>1:
		h.notify("Для разбора корня оставьте один элемент")
		return
	backup()
	if selection in parents:
		var row=parents[selection].children
		var at=row.find(n)
		row.remove_at(at)
		for child in n.children:
			child.size=n.size/n.children.size()
			row.insert(at,child)
			at+=1
	else: ui[mode]=n.children[0]
	selection=n.children[0].id
	apply_edit()
func shift(delta):
	if not selection in parents: return
	var row=parents[selection].children
	var i=row.find(parts[selection])
	if i+delta<0 or i+delta>=row.size(): return
	backup()
	row.insert(i+delta,row.pop_at(i))
	apply_edit()
func position_menu():
	h.sheet("Положение")
	if selection in parents: h.menu("Переместить к панели…",pick_destination,true)
	h.menu("Завершить выбор" if many else "Выбрать несколько",toggle_many)
	var row=h.stack(h.form_stack,true)
	h.menu("↑ Выше",shift.bind(-1),false,row)
	h.menu("↓ Ниже",shift.bind(1),false,row)
	for k in ["row","col","free"]:
		h.menu("В группу · "+{"row":"горизонтальную","col":"вертикальную","free":"свободную"}[k],wrap.bind(k))
	if parts[selection].type=="group": h.menu("Разобрать группу",ungroup)
	if selection in parents:
		for k in parts:
			if not contains(parts[selection],k) and k!=parents[selection].id and parts[k].type=="group":
				h.menu("В группу   ·   "+k,relocate.bind(k,4))
	h.menu("Дублировать",clone_node)
	h.menu("Убрать",remove)
func choose(id):
	select_layer(id,many)
	h.queue_redraw()
	if many: layers()
func layers():
	h.sheet("Компоненты")
	h.menu("Добавить",plus,true)
	h.menu("Несколько   ·   "+str(marked.size()) if many else "Выбрать несколько",toggle_many)
	if marked.size()>=2: h.menu("В группу…",position_menu,true)
	for id in parts:
		var n=parts[id]
		h.menu(title(n)+"   ·   "+id,choose.bind(id),selection==id or id in marked)
func action_box(key,label,items,value):
	h.info(label)
	var o=OptionButton.new()
	o.custom_minimum_size.y=36
	for item in items: o.add_item(item)
	o.select(maxi(0,items.find(value)))
	h.form_stack.add_child(o)
	h.fields[key]=o
func option(k):
	return h.fields[k].get_item_text(h.fields[k].selected)
func properties():
	var n=parts[selection]
	var free=selection in parents and parents[selection].axis=="free"
	h.sheet(title(n),func():
		if not (h.num("weight")>0 and h.num("weight")<=1000000): return h.warn("Вес должен быть положительным")
		var box={}
		if free:
			for key in ["x","y","w","h"]:
				var v=h.num(key)
				if not (v>=0 and v<=100): return h.warn("Введите проценты от 0 до 100")
				box[key]=v
			if box.w<1 or box.h<1 or box.w+box.x>100 or box.h+box.y>100: return h.warn("Элемент должен помещаться в группе")
		backup()
		if free: n.box=box
		n.label=h.val("label").left(180)
		if n.type=="text" and n.has("text"): n.text=n.label
		if n.type in BINDINGS: n.bind=option("binding")
		n.size=h.num("weight")
		n.disabled=h.fields.disabled.button_pressed
		n.hideTitle=h.fields.hide.button_pressed
		if n.type=="group": n.axis=option("axis")
		if n.type=="action": n.action=option("action")
		n.icon=option("icon")
		apply_edit()
		return true
	)
	h.sheet_design="Параметры компонента"
	h.entry("label","Текст" if n.type=="text" else "Заголовок",n.get("text",n.get("label","")))
	if n.type in BINDINGS: action_box("binding","Связь",BINDINGS[n.type],n.get("bind",""))
	if n.type=="command": h.menu("Править команду",command_form.bind(n))
	if n.type in ["action","picture","text"]: h.menu("Изображение…",image_menu)
	if n.type!="group": h.menu("Заменить компонент…",replace_menu)
	h.entry("weight","Вес",n.size)
	if n.type=="group": action_box("axis","Ось",["col","row","free"],n.axis)
	if n.type=="action": action_box("action","Действие",ACTIONS.keys(),n.get("action","play"))
	action_box("icon","Значок",h.art.library.keys(),glyph(n))
	for k in ["disabled","hide"]:
		var b=CheckBox.new()
		b.text="Отключить ввод" if k=="disabled" else "Скрыть заголовок"
		b.button_pressed=n.get("disabled" if k=="disabled" else "hideTitle",false)
		h.form_stack.add_child(b)
		h.fields[k]=b
	if free:
		var box=n.get("box",{"x":0,"y":0,"w":40,"h":38})
		for key in ["x","y","w","h"]: h.entry(key,key+" · %",box[key])
	h.menu("Оформление",style_menu)
func style_menu():
	h.sheet("Состояние")
	for k in ["normal","hover","pressed","selected","focus","disabled"]:
		h.menu({"normal":"Обычное","hover":"Наведение","pressed":"Нажатие","selected":"Выделение","focus":"Фокус","disabled":"Отключено"}[k],style_form.bind(k))
func style_form(state):
	var n=parts[selection]
	var style=n.get("style",{}).duplicate() if state=="normal" else n.get("states",{}).get(state,{}).duplicate()
	var codes=["accent","surface","bg","text","muted","border","elevated","note","reverse","event","fx"]
	var nums=LIMITS.keys()
	h.sheet("Оформление",func():
		for key in codes+nums:
			var v=h.val(key)
			if not v: style.erase(key)
			elif key in nums:
				if not Core.number(h.num(key)) or h.num(key)<LIMITS[key][0] or h.num(key)>LIMITS[key][1]: return h.warn(key+" · "+str(LIMITS[key]))
				style[key]=h.num(key)
			elif Color.html_is_valid(v) or ui.get("vars",{}).has(v): style[key]=v
			else: return h.warn("Нужен цвет #RRGGBB или имя переменной")
		backup()
		style.align=option("align")
		style.family=option("family")
		if state=="normal": n.style=style
		else:
			if not n.has("states"): n.states={}
			n.states[state]=style
		apply_edit()
		return true
	)
	h.info("Пустое поле наследует значение группы.")
	action_box("align","Выравнивание",["center","left","right"],style.get("align","center"))
	action_box("family","Шрифт",["sans","mono","serif"],style.get("family","sans"))
	h.menu("Цветовые переменные…",variables_menu)
	for k in nums+codes: h.entry(k,{"pad":"Отступ","radius":"Радиус","width":"Граница","font":"Шрифт","weight":"Насыщенность"}.get(k,k),style.get(k,""))
func store_preset():
	h.sheet("Сохранить пресет",func():
		var name=h.val("name").left(64)
		if not name or (presets.size()>=24 and not name in presets): return h.warn("Укажите имя. Максимум 24 пресета.")
		if presets.has(name): return h.warn("Такое имя уже занято")
		presets[name]=ui.duplicate(true)
		save_local()
		h.notify("Пресет сохранён")
		return true
	)
	h.entry("name","Имя","Макет "+str(presets.size()+1))
func copy_mode():
	backup()
	ui["wide" if mode=="compact" else "compact"]=ui[mode].duplicate(true)
	apply_edit()
func pick_preset(id):
	backup()
	ui=presets[id].duplicate(true)
	apply_edit()
func clear_layout():
	backup()
	ui[mode]=empty_group("row" if mode=="wide" else "col")
	apply_edit()
func preset_menu():
	h.sheet("Макет")
	h.menu("Тест макета",live_test,true)
	h.menu("Сохранить пресет",store_preset)
	h.menu("Цветовые переменные",variables_menu)
	h.menu("Ресурсы",image_menu)
	h.menu("Ширина холста",canvas_width)
	h.menu("Экспорт .swui",h.file_dialog.bind("layoutSave"))
	h.menu("Импорт .swui",h.file_dialog.bind("layoutOpen"))
	h.menu("Скопировать в другой режим",copy_mode)
	h.menu("Начать с пустого холста",clear_layout)
	h.menu("Настройки холста",layout_options)
	h.menu("Вернуть исходный макет",reset_layout)
	for id in presets:
		var row=h.stack(h.form_stack,true)
		h.menu(id,pick_preset.bind(id),false,row)
		h.menu("Убрать",erase_preset.bind(id),false,row)
func layout_options():
	h.sheet("Настройки холста",func():
		var v=h.num("break")
		if not (v>=320 and v<=3000): return h.warn("Ширина от 320 до 3000")
		backup()
		ui.breakpoint=v
		ui.hideBar=h.fields.hide.button_pressed
		ui.minimalChrome=ui.hideBar
		apply_edit()
		return true
	)
	h.entry("break","Компактный режим до, px",ui.get("breakpoint",940))
	var b=CheckBox.new()
	b.text="Скрыть транспорт"
	b.button_pressed=ui.get("hideBar",false)==true
	h.form_stack.add_child(b)
	h.fields.hide=b
func reset_layout():
	backup()
	ui=original.duplicate(true)
	apply_edit()
func switch_panel():
	h.sheet("Панели")
	for k in parts:
		if parts[k].type=="module":
			h.menu(title(parts[k]),choose_panel.bind(k))
	for pair in [["files","Файлы"],["preview","Превью"],["export","Экспорт"],["play","Пуск / пауза"]]:
		h.menu(pair[1],h.action.bind(pair[0]))
func choose_panel(k):
	focus_panel=k
	h.queue_redraw()

func action(id,v):
	if id=="advanced":
		enter()
		return true
	if not working: return false
	match id:
		"testUI": live_test()
		"builder":
			if not test_view: return false
			test_view=false
			h.page="builder"
			h.edit_variant=mode
		"leaveUI":
			if h.modules.active: h.modules.leave()
			else: resume({})
		"restoreUI": reset_layout()
		"switchPanel": switch_panel()
		"uiUndo","uiRedo": undo(id=="uiRedo")
		"nodeOps","position": position_menu()
		"addNode": plus()
		"layers": layers()
		"editNode","props": properties()
		"changeStyle": style_menu()
		"cloneNode": clone_node()
		"deleteNode": remove()
		"treeAccent":
			backup()
			if not ui[mode].has("style"): ui[mode].style={}
			ui[mode].style.accent="#"+h.ACCENTS[v].to_html(false)
			h.accent=h.ACCENTS[v]
		"layout": preset_menu()
		"savePreset": store_preset()
		_:
			if id.begins_with("ui-"): widget(id.trim_prefix("ui-"))
			else: return false
	return true

func mime(b):
	if b.size()<32: return ""
	if b.slice(0,8).hex_encode()=="89504e470d0a1a0a": return "png"
	if b[0]==255 and b[1]==216: return "jpeg"
	if b.slice(0,4).get_string_from_ascii()=="RIFF" and b.slice(8,12).get_string_from_ascii()=="WEBP": return "webp"
	return ""
func decode_image(bytes):
	if bytes.size()<32 or bytes.size()>1000000: return null
	var img=Image.new()
	var w=0
	var ht=0
	match mime(bytes):
		"png":
			w=bytes.slice(16,20).hex_encode().hex_to_int()
			ht=bytes.slice(20,24).hex_encode().hex_to_int()
		"jpeg":
			var i=2
			while i+9<bytes.size() and bytes[i]==255:
				if bytes[i+1] in [192,193,194]:
					w=bytes[i+7]*256+bytes[i+8]
					ht=bytes[i+5]*256+bytes[i+6]
					break
				i+=2+bytes[i+2]*256+bytes[i+3]
		"webp":
			match bytes.slice(12,16).get_string_from_ascii():
				"VP8 ":
					w=bytes.decode_u16(26)&16383
					ht=bytes.decode_u16(28)&16383
				"VP8L":
					w=1+(bytes.decode_u32(21)&16383)
					ht=1+((bytes.decode_u32(21)>>14)&16383)
				"VP8X":
					w=1+(bytes.decode_u32(24)&16777215)
					ht=1+(bytes.decode_u32(27)&16777215)
	if w<1 or ht<1 or w>1536 or ht>1536: return null
	match mime(bytes):
		"png":
			if img.load_png_from_buffer(bytes)!=OK: return null
		"jpeg":
			if img.load_jpg_from_buffer(bytes)!=OK: return null
		"webp":
			if img.load_webp_from_buffer(bytes)!=OK: return null
	return ImageTexture.create_from_image(img)

func add_image(path):
	var bytes=Files.read_bytes(path,1000000)
	var texture=decode_image(bytes)
	if not texture:
		h.notify("PNG, JPG или WebP до 1 МБ, размером до 1536 × 1536")
		return
	var n=fresh("picture")
	n.image=key().replace("_","-")
	n.label=path.get_file().get_basename()
	if not ui.has("assets"): ui.assets={}
	var resource={"name":path.get_file(),"src":"data:image/"+mime(bytes)+";base64,"+Marshalls.raw_to_base64(bytes)}
	if pending_image:
		pending_image=false
		backup()
		ui.assets[n.image]=resource
		parts[selection].image=n.image
		apply_edit()
	else:
		add(n)
		if selection==n.id: ui.assets[n.image]=resource
	h.queue_redraw()
func clear_selection():
	many=false
	marked=[]
	drag={}
	slider={}
	pending_image=false

func select_layer(id,append=false):
	if id not in parts: return
	if not append:
		marked=[]
		selection=id
		return
	if id not in parents or selection not in parents or parents[id].id!=parents[selection].id:
		h.notify("Выберите элементы внутри одной группы")
		return
	if not marked: marked=[selection]
	if id in marked:
		if marked.size()>1: marked.erase(id)
	else: marked.append(id)
	selection=marked.back()

func toggle_many():
	many=not many
	marked=[selection] if many and selection in parents else []
	if many and not marked and parts[selection].get("children",[]):
		selection=parts[selection].children[0].id
		marked=[selection]
	layers()

func pick_destination():
	h.sheet("Куда перенести")
	for id in parts:
		if not contains(parts[selection],id):
			h.menu("Весь холст" if id==ui[mode].id else title(parts[id])+" · "+id,pick_edge.bind(id))

func pick_edge(id):
	h.sheet("Положение · "+title(parts[id]))
	h.sheet_design="Край панели"
	for k in 4: h.menu(["Слева","Справа","Выше","Ниже"][k],relocate.bind(id,k))
	if parts[id].type=="group": h.menu("Внутрь группы",relocate.bind(id,4))
	elif not contains(parts[id],selection): h.menu("Поменять местами",relocate.bind(id,4))

func command_ok(c):
	if not c is Dictionary or c.get("op") not in COMMANDS: return false
	match c.op:
		"seek": return Core.number(c.get("time")) and c.time>=0 and c.time<=86400
		"speed": return Core.number(c.get("value")) and c.value>=0.25 and c.value<=2
		"grid": return Core.number(c.get("division",1)) and int(c.get("division",1))==c.get("division",1) and int(c.get("division",1)) in Core.DIVISIONS and c.get("enabled",true) is bool
		"snapMode": return c.get("value") in ["grid","onset","grid-onset"]
	return true
func command_form(node=null):
	var cmd=node.command if node!=null else {"op":"play"}
	h.sheet("Команда",func():
		var c={"op":option("op")}
		match c.op:
			"seek": c.time=h.num("time")
			"speed": c.value=h.num("rate")
			"grid":
				c.enabled=option("grid")=="Вкл"
				c.division=int(option("division"))
			"snapMode": c.value=option("snap")
		if not command_ok(c): return h.warn("Проверьте значения")
		if node==null:
			var item=fresh("command")
			item.command=c
			item.label=h.val("label") if h.val("label") else c.op
			add(item)
		else:
			backup()
			node.command=c
			node.label=h.val("label")
			apply_edit()
		return true
	)
	h.entry("label","Подпись",node.get("label","") if node!=null else "")
	action_box("op","Команда",COMMANDS,cmd.op)
	h.entry("time","seek · секунды",cmd.get("time",h.time))
	h.entry("rate","speed · скорость",cmd.get("value",1) if cmd.op=="speed" else 1)
	action_box("grid","grid · сетка",["Вкл","Выкл"],"Вкл" if cmd.get("enabled",true) else "Выкл")
	action_box("division","grid · деление",["1","2","3","4","6","8"],str(int(cmd.get("division",2))))
	action_box("snap","snapMode · привязка",["grid","onset","grid-onset"],cmd.get("value","grid"))

func replace_menu():
	h.sheet("Заменить компонент")
	for k in TYPES:
		if k not in ["module","group","picture","command"]: h.menu(TYPES[k],swap_type.bind(k))
	for id in h.modules.registry:
		if not h.modules.available(id): continue
		var pkg=h.modules.registry[id]
		h.menu(pkg.name,swap_type.bind("module",id))
		for p in pkg.get("contributes",[]): h.menu(str(p.get("name",p.id)),swap_type.bind("module",id,p.id))
func swap_type(type,id="",part=""):
	var old=parts[selection]
	var n=fresh(type)
	for k in ["id","size","style","box","states","label"]:
		if old.has(k): n[k]=old[k]
	if type in BINDINGS: n.bind=BINDINGS[type][0]
	if type=="module":
		n.module=id
		if part: n.part=part
	if type=="action": n.action="play"
	backup()
	replace_node(old,n)
	apply_edit()

func variables_menu():
	h.sheet("Цветовые переменные")
	h.menu("Добавить переменную",variable_form,true)
	for k in ui.get("vars",{}): h.menu(k+"   "+ui.vars[k],variable_form.bind(k))
func variable_form(key=""):
	h.sheet("Переменная цвета",func():
		var id=key if key else h.val("name")
		var color=h.val("color")
		if not RegEx.create_from_string("^[a-zA-Z0-9_-]{1,32}$").search(id) or id in h.modules.DEFAULT or id in ["custom","__proto__","constructor","prototype"]: return h.warn("Укажите уникальное имя")
		if not key and id in ui.get("vars",{}): return h.warn("Имя занято")
		if not Color.html_is_valid(color): return h.warn("Нужен цвет #RRGGBB")
		backup()
		if not ui.has("vars"): ui.vars={}
		ui.vars[id]="#"+Color.html(color).to_html(false)
		var token=option("token")
		if token!="—":
			var node=parts[selection]
			if not node.has("style"): node.style={}
			node.style[token]=id
		apply_edit()
		return true
	)
	if not key: h.entry("name","Имя","")
	h.entry("color","Цвет",ui.get("vars",{}).get(key,"#"+h.accent.to_html(false)))
	action_box("token","Применить к компоненту",["—","accent","surface","elevated","text","border","bg","note","fx","event"],"—")

func image_menu():
	h.sheet("Изображения")
	h.menu("Загрузить изображение",func():
		pending_image=parts[selection].type in ["picture","action","text"]
		h.file_dialog("image")
	,true)
	if parts[selection].has("image"): h.menu("Отвязать",use_image.bind(""))
	for k in ui.get("assets",{}):
		var v=ui.assets[k]
		var row=h.stack(h.form_stack,true)
		h.menu(str(v.get("name",k)) if v is Dictionary else k,use_image.bind(k),false,row)
		h.menu("Удалить",delete_image.bind(k),false,row)
func use_image(id):
	if parts[selection].type not in ["picture","action","text"]:
		var n=fresh("picture")
		n.image=id
		add(n)
		return
	backup()
	if id: parts[selection].image=id
	else: parts[selection].erase("image")
	apply_edit()
func uses_image(n,id):
	if n.get("image",n.get("asset",""))==id:return true
	if n.type=="group":
		for c in n.children:
			if uses_image(c,id):return true
	return false
func delete_image(id):
	if uses_image(ui.wide,id) or uses_image(ui.compact,id):
		h.notify("Изображение используется в макете")
		return
	backup()
	ui.assets.erase(id)
	apply_edit()
func erase_preset(id):
	h.confirm("Убрать пресет?",id,func():
		presets.erase(id)
		save_local()
	,"Убрать")
func canvas_width():
	h.sheet("Ширина холста",func():
		var w=h.num("width")
		if not Core.number(w) or (w!=0 and (w<160 or w>3000)): return h.warn("От 160 до 3000 px или 0")
		widths[mode]=w
		h.queue_redraw()
		return true)
	h.entry("width","Ширина, px · 0 для автоматической",widths[mode])
	h.menu("Вписать в экран",func():
		widths[mode]=0
		h.queue_redraw())
func live_test():
	test_view=true
	h.page="editor"
	h.preview_large=false
	h.queue_redraw()
func caption(r,value,fs,fg,style):
	var family=style.get("family","sans")
	if family not in ["sans","mono","serif"]: family="sans"
	var weight=int(num(style,"weight",600,100,900))
	var spacing=int(num(style,"spacing",0,-3,16))
	var key=family+str(weight)+"_"+str(spacing)
	if not cache_fonts.has(key):
		if cache_fonts.size()>60: cache_fonts.clear()
		var face=SystemFont.new()
		face.font_names=PackedStringArray({"sans":["Segoe UI","Roboto","Noto Sans"],"mono":["Consolas","Noto Sans Mono","monospace"],"serif":["Georgia","Noto Serif","serif"]}[family])
		face.font_weight=weight
		var f=FontVariation.new()
		f.base_font=face
		f.spacing_glyph=spacing
		cache_fonts[key]=f
	var font=cache_fonts[key]
	var a={"left":HORIZONTAL_ALIGNMENT_LEFT,"center":HORIZONTAL_ALIGNMENT_CENTER,"right":HORIZONTAL_ALIGNMENT_RIGHT}.get(style.get("align","center"),HORIZONTAL_ALIGNMENT_CENTER)
	var size=mini(int(fs),maxi(6,int(r.size.y*0.75)))
	h.draw_string(font,Vector2(r.position.x,r.get_center().y+(font.get_ascent(size)-font.get_descent(size))*0.5),str(value).left(200),a,r.size.x,size,fg)

func range_spec(bind_key):
	match bind_key:
		"volume": return [0.0,1.0,h.volume]
		"seek": return [0.0,maxf(0.01,h.duration),h.time]
		"speed": return [0.25,2.0,h.rate]
		"zoom": return [22.0,500.0,h.zoom]
		"division": return [0,Core.DIVISIONS.size()-1,Core.DIVISIONS.find(h.doc.division)]
		"bpm": return [30.0,300.0,h.doc.data.bpm]
	return []
func range_widget(n,r,style,fg):
	var key=n.get("bind","volume")
	var spec=range_spec(key)
	if not spec or r.size.x<34:return
	var val=slider.last if slider.get("id")==n.id and slider.last!=null else spec[2]
	var accent=col(style,"accent",h.accent)
	var y=r.get_center().y
	if r.size.y>45:
		var value=readout(key) if key in ["volume","speed","division"] else (h.stamp(val) if key=="seek" else str(snappedf(val,0.1)))
		h.spectrum.draw_text(Rect2(r.position.x+5,y-22,r.size.x-10,21),n.get("label",key)+"   "+value,12,fg,true,true)
		y+=10
	var left=r.position.x+12
	var pos=left+(r.size.x-24)*clampf(inverse_lerp(float(spec[0]),float(spec[1]),float(val)),0,1)
	h.stroke(left,y,r.end.x-12,y,h.BORDER,4)
	h.stroke(left,y,pos,y,accent,4)
	h.draw_circle(Vector2(pos,y),7,accent)
	h.hit(r,"uiSlider",n.id)
func slide(p,commit=false):
	var id=slider.id
	if id not in parts: return
	var key=parts[id].get("bind","volume")
	var spec=range_spec(key)
	if not spec: return
	var t=clampf((p.x-slider.area.position.x-12)/maxf(1,slider.area.size.x-24),0,1)
	var val=lerpf(float(spec[0]),float(spec[1]),t)
	slider.last=val
	match key:
		"volume":
			h.volume=val
			h.audio.volume_db=linear_to_db(val)
			if commit: h.save_prefs()
		"speed":
			h.rate=snappedf(val,0.05)
			h.audio.pitch_scale=h.rate
		"seek": h.seek_to(val)
		"zoom": h.magnify(val/h.zoom,h.time)
		"division": h.doc.division=Core.DIVISIONS[roundi(val)]
		"bpm":
			if commit:
				var pts=h.doc.points()
				pts[0].bpm=snappedf(val,0.1)
				h.doc.tempo(pts)
	h.queue_redraw()
