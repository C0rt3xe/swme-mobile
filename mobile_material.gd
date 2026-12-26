@tool
extends RefCounted
## Material surfaces for the editor and its native sheets. Playfield art
## and module-defined palettes belong to their respective renderers.
const PALETTES=[
	{"base":Color("111318"),"panel":Color("191c22"),"raised":Color("292e36"),"well":Color("11151c"),
	 "edge":Color("434751"),"ink":Color("e2e2e9"),"muted":Color("bbc3ce"),
	 "note":Color("88deff"),"reverse":Color("fbc06d"),"event":Color("62e9cf"),"fx":Color("baaaff")},
	{"base":Color("0e161f"),"panel":Color("15232e"),"raised":Color("253645"),"well":Color("0c1720"),
	 "edge":Color("405563"),"ink":Color("e0edf2"),"muted":Color("b2c7d1"),
	 "note":Color("58e4ca"),"reverse":Color("ffb77e"),"event":Color("8dcaff"),"fx":Color("d1b4ff")},
	{"base":Color("191517"),"panel":Color("241f22"),"raised":Color("393134"),"well":Color("191519"),
	 "edge":Color("564a50"),"ink":Color("f2e8e5"),"muted":Color("d2c2bf"),
	 "note":Color("ffa67f"),"reverse":Color("90ccff"),"event":Color("88e2c3"),"fx":Color("d4b5ff")},
	{"base":Color("161321"),"panel":Color("211d2e"),"raised":Color("353047"),"well":Color("151223"),
	 "edge":Color("514b67"),"ink":Color("eee8f6"),"muted":Color("c8bfd9"),
	 "note":Color("ff94bd"),"reverse":Color("ffce83"),"event":Color("b3b4ff"),"fx":Color("80e3d3")}
]
var h
var tint:Color
var active_index:=-1

func _init(host):
	h=host

func apply_palette():
	var index=int(h.prefs.theme)
	active_index=index
	var p=PALETTES[index]
	h.accent=h.ACCENTS[index]
	tint=p.panel.lerp(h.accent,0.19)
	h.BG=p.base
	h.SURFACE=p.panel
	h.RAISED=p.raised
	h.INSET=p.well
	h.TXT=p.ink
	h.DIM=p.muted
	h.BORDER=p.edge
	h.DARK=p.well
	h.dock.surface.bg_color=p.panel
	h.dock.surface.border_color=p.edge
	var s=h.spectrum
	s.BG=p.base
	s.SURF=p.panel
	s.FIELD=p.raised
	s.LINE=p.edge
	s.FG=p.ink
	s.MUTED=p.muted
	s.DARK=p.well
	s.BLACK=p.well
	s.SEL=tint
	s.NOTE=p.note
	s.REV=p.reverse
	s.HOVER=p.raised.lerp(h.accent,0.12)
	s.EV=p.event
	s.FX=p.fx
	for line in s.fields.values(): s.style_field(line)
	if h.timeline_actions: h.timeline_actions.refresh_palette()
	if h.open_sheet:
		style_sheet()
		refresh_controls(h.open_sheet)

func style_sheet():
	h.sheet_back.color=Color(0,0,0,0.6)
	var panel=h.style(h.SURFACE,Color.TRANSPARENT,26)
	panel.set_content_margin_all(14)
	panel.content_margin_top=9
	panel.shadow_color=Color(0,0,0,0.2)
	panel.shadow_size=8
	h.open_sheet.add_theme_stylebox_override("panel",panel)
	var column=h.open_sheet.get_child(0)
	var header=column.get_child(0)
	var heading=header.get_child(0)
	heading.add_theme_font_size_override("font_size",20)
	heading.add_theme_color_override("font_color",h.TXT)
	var close=header.get_node("Close")
	close.custom_minimum_size=Vector2(48,48)
	close.text=""
	close.accessibility_name="Закрыть"
	close.icon=h.art.texture("x")
	close.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
	decorate(close,"close")
	h.form_stack.add_theme_constant_override("separation",5)
	var scroll=h.sheet_box.get_v_scroll_bar()
	var track=StyleBoxEmpty.new()
	track.content_margin_left=5
	scroll.add_theme_stylebox_override("scroll",track)
	for key in ["grabber","grabber_highlight","grabber_pressed"]:
		var thumb=h.style(Color(h.DIM,0.46),Color.TRANSPARENT,3)
		thumb.set_content_margin_all(0)
		scroll.add_theme_stylebox_override(key,thumb)

func field(line):
	line.custom_minimum_size.y=48
	line.add_theme_color_override("font_color",h.TXT)
	line.add_theme_color_override("caret_color",h.accent)
	line.add_theme_color_override("selection_color",tint)
	line.add_theme_stylebox_override("normal",h.style(h.RAISED,h.BORDER,12))
	line.add_theme_stylebox_override("focus",h.style(h.RAISED,h.accent,12))

func refresh_controls(parent):
	for node in parent.get_children():
		if node is Button and node.has_meta("role"):
			decorate(node,node.get_meta("role"))
		elif node is LineEdit:
			field(node)
		elif node is Label and node!=h.sheet_error:
			node.add_theme_color_override("font_color",h.accent if node.has_meta("section") else (h.TXT if node.get_parent()==h.open_sheet.get_child(0).get_child(0) else h.DIM))
		elif node is Container: refresh_controls(node)

func decorate(b,role):
	b.set_meta("role",role)
	var main=role=="primary"
	var row=role in ["row","danger","switch","link","selected"]
	var bg=h.accent if main else (tint if role=="selected" else h.RAISED)
	var fg=h.DARK if main else (Color("ffb4ab") if role=="danger" else h.TXT)
	var radius=12 if row else (20 if role in ["primary","close","cancel"] else 14)
	if role=="theme":
		bg=PALETTES[b.get_meta("index")].raised
		fg=PALETTES[b.get_meta("index")].ink
	if role=="tab" or role=="cancel": bg=Color.TRANSPARENT
	b.custom_minimum_size.y=52 if row else 48
	if role=="theme": b.custom_minimum_size.y=64
	b.expand_icon=true
	b.add_theme_constant_override("icon_max_width",20)
	b.add_theme_constant_override("h_separation",13)
	b.add_theme_font_override("font",h.font_normal if row else h.font_bold)
	b.add_theme_font_size_override("font_size",13 if role=="tab" else 15)
	b.alignment=HORIZONTAL_ALIGNMENT_LEFT if row else HORIZONTAL_ALIGNMENT_CENTER
	b.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	for state in ["normal","hover","pressed","focus","disabled","hover_pressed"]:
		var color=bg
		var edge=Color.TRANSPARENT
		if state=="focus":
			color=Color.TRANSPARENT
			if role!="theme": edge=Color(h.accent,0.6)
		elif state=="hover": color=bg.lerp(fg,0.07)
		elif "pressed" in state and role!="switch": color=bg.lerp(fg,0.14)
		if role=="theme" and state!="focus":
			var idx=b.get_meta("index")
			edge=h.ACCENTS[idx] if h.prefs.theme==idx else Color(PALETTES[idx].muted,0.28)
		var box=h.style(color,edge,6 if "pressed" in state and role not in ["theme","switch"] else radius)
		box.set_content_margin_all(0)
		box.content_margin_left=14 if row else 4
		if b.has_meta("glyph"): box.content_margin_left=47
		box.content_margin_right=66 if role=="switch" else (32 if role=="link" else 4)
		if role=="theme" and h.prefs.theme==b.get_meta("index"): box.set_border_width_all(2)
		b.add_theme_stylebox_override(state,box)
		var key="" if state=="normal" else state+"_"
		var text_color=h.DIM if state=="disabled" else fg
		if role=="cancel": text_color=h.accent
		b.add_theme_color_override("font_"+key+"color",text_color)
		b.add_theme_color_override("icon_"+state+"_color",h.accent if row and role!="danger" and state!="disabled" else text_color)
	b.queue_redraw()

func row_button(b,icon="",link=false,selected=false):
	if icon in ["duplicate","paste","copy"]:
		b.set_meta("glyph",icon)
		b.draw.connect(func():
			h.timeline_actions.draw_glyph(b,icon,Vector2(24,b.size.y/2),19,h.DIM if b.disabled else h.accent)
		)
	elif icon: b.icon=h.art.texture(icon)
	var danger=b.text.begins_with("Удалить") or b.text.begins_with("Отозвать")
	decorate(b,"danger" if danger else ("selected" if selected else ("link" if link else "row")))
	if link:
		b.draw.connect(func():
			var p=Vector2(b.size.x-18,b.size.y/2)
			b.draw_polyline(PackedVector2Array([p+Vector2(-3,-5),p+Vector2(2,0),p+Vector2(-3,5)]),h.DIM,1.8,true)
		)

# Tabs stay above the scroll container. Each page keeps its native Buttons,
# including the stable Mobile_ names used by the 2D layout editor.
func pages(names):
	var column=h.open_sheet.get_child(0)
	var tabs=h.stack(column,true)
	tabs.name="ToolTabs"
	column.move_child(tabs,1)
	tabs.add_theme_constant_override("separation",4)
	var sections=[]
	for title in names:
		var page=h.stack(h.form_stack)
		page.add_theme_constant_override("separation",4)
		var b=h.native_button(tabs,title,show_page.bind(tabs,sections,sections.size()))
		b.name="Tab"+str(sections.size())
		decorate(b,"tab")
		sections.append(page)
	show_page(tabs,sections,0)
	return sections

func show_page(tabs,sections,idx):
	for i in sections.size():
		var b=tabs.get_child(i)
		var active=i==idx
		sections[i].visible=active
		var bg=tint if active else Color.TRANSPARENT
		var edge=Color(h.accent,0.36) if active else Color.TRANSPARENT
		for state in ["normal","hover"]:
			var box=h.style(bg if state=="normal" else bg.lerp(h.accent,0.09),edge,10)
			box.set_content_margin_all(0)
			b.add_theme_stylebox_override(state,box)
		b.add_theme_color_override("font_color",h.accent if active else h.DIM)
		b.accessibility_name=b.text+(", выбрано" if active else "")
	h.sheet_box.scroll_vertical=0

func palette_pages(edit_favorites):
	h.sheet("Избранное" if edit_favorites else "Палитра",Callable(),"","mobilePalette")
	var groups=pages(["Стрелки","События","Эффекты"])
	if not edit_favorites:
		h.menu("Настроить избранное",h.favorite_menu,false,groups[0],"settings",true)
		h.tool(groups[0],"bigNote","Большая нота","music",true)
		if h.favorite:
			section("Избранное",groups[0])
			for key in h.favorite:
				h.menu(h.note_name(key),h.pick_replace.bind(key,false),key==h.brush,groups[0],"check")
			section("Направления",groups[0])
	var pools=[h.Core.DIRECTIONS,h.Core.EVENTS,h.Core.FX]
	for i in pools.size():
		var row
		for j in pools[i].size():
			var key=pools[i][j]
			if edit_favorites:
				var b=h.native_button(groups[i],h.note_name(key),func(): pass)
				b.toggle_mode=true
				b.button_pressed=key in h.favorite
				style_favorite(b)
				b.toggled.connect(set_favorite.bind(b,key))
			elif i==0:
				if j%2==0: row=h.stack(groups[i],true)
				var b=h.menu(h.note_name(key),h.pick_replace.bind(key,false),key==h.brush,row)
				b.draw.connect(draw_direction.bind(b,j,key==h.brush))
				for state in ["normal","hover","pressed","focus","hover_pressed"]:
					b.get_theme_stylebox(state).content_margin_left=27
			else:
				h.menu(h.note_name(key),h.pick_replace.bind(key,false),key==h.brush,groups[i],"event" if i==1 else "fx")

func draw_direction(b,idx,selected):
	h.arrow(Vector2(17,b.size.y*0.5),idx,h.DARK if selected else h.accent,17,b)

func style_favorite(b):
	b.icon=h.art.texture("check" if b.button_pressed else "plus")
	decorate(b,"selected" if b.button_pressed else "row")

func set_favorite(on,b,key):
	if on: h.favorite.append(key)
	else: h.favorite.erase(key)
	h.save_prefs()
	style_favorite(b)

func section(title,parent=null):
	var label=h.text_node(title,13,h.accent)
	label.set_meta("section",true)
	label.add_theme_font_override("font",h.font_bold)
	label.custom_minimum_size.y=29
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	(parent if parent else h.form_stack).add_child(label)
	return label

func switch_row(key,title,value):
	var b=h.native_button(h.form_stack,title,func(): pass)
	b.toggle_mode=true
	b.button_pressed=value
	b.accessibility_name=title
	decorate(b,"switch")
	h.fields[key]=b
	b.draw.connect(func():
		var on=b.button_pressed
		var r=Rect2(b.size.x-58,b.size.y/2-13,46,26)
		var style=h.style(h.accent if on else h.BORDER,Color.TRANSPARENT,13)
		b.draw_style_box(style,r)
		b.draw_circle(r.get_center()+Vector2(10 if on else -10,0),10 if on else 8,h.DARK if on else h.TXT,true,-1,true)
	)

func theme_picker():
	var line
	for idx in PALETTES.size():
		if idx%2==0: line=h.stack(h.form_stack,true)
		var b=h.native_button(line,"",h.change_theme.bind(idx))
		b.name="Theme"+str(idx)
		b.accessibility_name=h.THEMES[idx]
		b.set_meta("index",idx)
		decorate(b,"theme")
		b.draw.connect(draw_swatch.bind(b,idx))

func draw_swatch(b,idx):
	var p=PALETTES[idx]
	var color=h.ACCENTS[idx]
	var center=Vector2(28,b.size.y/2)
	b.draw_circle(center,17,p.base,true,-1,true)
	b.draw_circle(center+Vector2(-5,-4),8,color,true,-1,true)
	b.draw_circle(center+Vector2(6,-2),6,p.fx,true,-1,true)
	b.draw_circle(center+Vector2(0,7),5,p.event,true,-1,true)
	b.draw_string(h.font_bold,Vector2(53,center.y+5),h.THEMES[idx],HORIZONTAL_ALIGNMENT_LEFT,-1,14,p.ink)
	if h.prefs.theme==idx:
		b.draw_texture_rect(h.art.texture("check"),Rect2(b.size.x-25,8,17,17),false,color)

