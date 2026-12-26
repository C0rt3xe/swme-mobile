extends Control
var art
var BG=Color("040b1d")
var SURFACE=Color("101a2a")
var RAISED=Color("1c2b40")
var INSET=Color("0a1424")
var BORDER=Color("26364b")
var TXT=Color("eef6ff")
var DIM=Color("a6bad0")
const MINT=Color("5ae0c4")
const GOLD=Color("ffbd76")
const PINK=Color("ff82a6")
const SKY=Color("6ebeff")
var DARK=Color("05203a")
const THEMES=["Лёд","Лагуна","Персик","Роза"]
const ACCENTS=[Color("b5c9ee"),Color("9edbd3"),Color("ffd0b2"),Color("f1bfdf")]
const ICONS={
	"music":[[8,18,8,6,20,3,20,15],[8,18,6,16,3,17,2,20,5,21,8,20,8,18],[20,15,18,13,15,14,14,17,17,18,20,17,20,15]],
	"inspect":[[3,3,21,3,21,21,3,21,3,3],[12,3,12,21],[6,7,8,7],[6,11,8,11]],
	"pointer":[[4,3,20,10,13,12,10,20,4,3],[13,12,20,20]],
	"zoom":[[16,16,21,21],[16,6,18,10,17,14,14,17,10,18,6,16,3,13,3,8,6,4,10,3,14,4,16,6],[8,10,13,10],[10.5,7.5,10.5,12.5]],
	"start":[[5,4,5,20],[19,5,9,12,19,19,19,5]],
	"undo":[[9,5,3,11,9,17],[3,11,15,11,19,12,21,15,21,19]],
	"redo":[[15,5,21,11,15,17],[21,11,9,11,5,12,3,15,3,19]],
	"folder":[[2,6,2,19,22,19,22,8,12,8,10,5,2,5,2,6]],
	"export":[[12,3,12,15],[7,10,12,15,17,10],[3,15,3,20,21,20,21,15]],
	"plus":[[5,12,19,12],[12,5,12,19]],"minus":[[5,12,19,12]],
	"x":[[5,5,19,19],[5,19,19,5]],"more":[[4,12,5,12],[11,12,12,12],[18,12,19,12]],
	"roll":[[3,5,21,5],[3,12,21,12],[3,19,21,19],[8,2,8,8],[16,9,16,15],[10,16,10,22]],
	"stack":[[2,8,12,3,22,8,12,13,2,8],[2,12,12,17,22,12],[2,16,12,21,22,16]],
	"layout":[[3,3,21,3,21,21,3,21,3,3],[10,3,10,21],[10,12,21,12]],
	"modules":[[3,3,10,3,10,10,3,10,3,3],[14,3,21,3,21,10,14,10,14,3],[3,14,10,14,10,21,3,21,3,14],[14,17,22,17],[18,13,18,21]],
	"pen":[[3,21,5,15,17,3,21,7,9,19,3,21],[14,6,18,10]],
	"hand":[[6,14,6,6,8,4,10,6,10,12,10,4,12,2,14,4,14,12,14,6,16,4,18,6,18,13,18,9,20,7,22,9,21,16,17,21,10,21,3,15,3,13,6,14]],
	"check":[[4,12,10,18,21,6]],"grid":[[3,8,21,8],[3,16,21,16],[8,3,8,21],[16,3,16,21]],
	"turn":[[5,14,5,5,17,5],[13,1,17,5,13,9],[19,10,19,19,7,19],[11,15,7,19,11,23]],
	"screen":[[3,4,21,4,21,17,3,17,3,4],[12,17,12,21],[8,21,16,21]],
	"wave":[[3,10,3,14],[8,5,8,19],[13,2,13,22],[18,7,18,17],[22,10,22,14]],
	"fx":[[14,2,4,14,12,14,10,22,21,9,13,9,14,2]],
	"event":[[5,22,5,3,20,3,17,8,20,13,5,13]],
	"trash":[[3,6,21,6],[9,6,9,3,15,3,15,6],[6,6,7,21,17,21,18,6],[10,10,10,17],[14,10,14,17]],
	"copy":[[8,8,21,8,21,21,8,21,8,8],[5,15,3,15,3,3,15,3,15,5]],
	"expand":[[3,9,3,3,9,3],[15,3,21,3,21,9],[21,15,21,21,15,21],[9,21,3,21,3,15]],
	"back":[[11,4,3,12,11,20],[3,12,21,12]],"down":[[6,9,12,15,18,9]],
	"right":[[9,5,16,12,9,19]],"save":[[4,3,17,3,21,7,21,21,4,21,4,3],[8,3,8,9,16,9,16,3],[8,21,8,14,16,14,16,21]],
	"multi":[[6,6,18,6,18,18,6,18,6,6],[2,13,2,2,13,2],[11,22,22,22,22,11]]
}
var accent:Color=ACCENTS[0]
var font_normal:Font
var font_bold:Font
var targets:Array=[]
var hover:=""
var compact:=false
var slim:=false
var boxes:Dictionary={}

func theme_from_accent(value):
	# Existing SWME.UI files store the accent rather than a theme ID.
	for i in ACCENTS.size():
		if value=="#"+ACCENTS[i].to_html(false): return i
	return {"#68ddc7":1,"#ffb785":2,"#ffb0ce":3,"#a1d5c6":1,"#f6bb90":2,"#f2b8d2":3}.get(value,-1)

func setup_skin():
	font_normal=ThemeDB.fallback_font
	var b=FontVariation.new()
	b.base_font=font_normal
	b.variation_embolden=0.53
	font_bold=b
	mouse_default_cursor_shape=Control.CURSOR_ARROW

func fade(c:Color,a:float) -> Color:
	return Color(c,a)

func box(r:Rect2,c:Color,radius=8,edge=Color.TRANSPARENT):
	if not r.has_area(): return
	if not radius:
		draw_rect(r,c)
		if edge.a: draw_rect(r,edge,false,1)
		return
	var k=[c,radius,edge]
	if not boxes.has(k):
		var s=StyleBoxFlat.new()
		s.bg_color=c
		s.set_corner_radius_all(radius)
		s.anti_aliasing=true
		s.corner_detail=6
		if edge.a:
			s.border_color=edge
			s.set_border_width_all(1)
		if boxes.size()>160: boxes.clear()
		boxes[k]=s
	draw_style_box(boxes[k],r)

func stroke(x,y,x1,y1,col=BORDER,w=1.0):
	draw_line(Vector2(x,y),Vector2(x1,y1),col,w,true)

func label(r:Rect2,s,fs=14,c=TXT,bold=false,align=HORIZONTAL_ALIGNMENT_LEFT):
	if r.size.x<5: return
	var f=font_bold if bold else font_normal
	var y=r.get_center().y+(f.get_ascent(fs)-f.get_descent(fs))*0.5
	var val=str(s).replace("\n"," ")
	if f.get_string_size(val,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x>r.size.x:
		var lo=0
		var hi=mini(val.length(),140)
		while hi>lo:
			var m=(hi+lo+1)>>1
			if f.get_string_size(val.left(m)+"…",HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x<=r.size.x: lo=m
			else: hi=m-1
		val=val.left(lo)+"…" if lo else ""
	draw_string(f,Vector2(round(r.position.x),round(y)),val,align,round(r.size.x),fs,c)

func center(r:Rect2,s,fs=14,c=TXT,bold=false):
	label(r,s,fs,c,bold,HORIZONTAL_ALIGNMENT_CENTER)

func symbol(mid:Vector2,id:String,col=TXT,d=18.0):
	if art and art.library.has(id):
		art.draw(id,mid,d,col)
		return
	var a=mid-Vector2.ONE*d*0.5
	var s=d/24.0
	if id=="play":
		draw_colored_polygon(PackedVector2Array([a+Vector2(6,3)*s,a+Vector2(21,12)*s,a+Vector2(6,21)*s]),col)
	elif id=="pause":
		for x in [5,14]: draw_rect(Rect2(a+Vector2(x,4)*s,Vector2(5,16)*s),col)
	elif id=="settings":
		draw_circle(mid,7*s,col,false,1.6,true)
		draw_circle(mid,2.35*s,col,true,-1,true)
		for i in 8:
			var v=Vector2.RIGHT.rotated(i*PI/4)*s
			draw_line(mid+v*7,mid+v*10,col,2.5,true)
	elif id=="star":
		for i in 4:
			var v=Vector2.RIGHT.rotated(i*PI/4)*s
			draw_line(mid-v*10,mid+v*10,col,2.7,true)
	else:
		for path in ICONS.get(id,[]):
			var pts=PackedVector2Array()
			for j in range(0,path.size(),2): pts.append(a+Vector2(path[j],path[j+1])*s)
			draw_polyline(pts,col,clampf(d*0.08,1.0,1.65),true)

func arrow(mid:Vector2,i:int,col:Color,d=16.0,canvas=self):
	var weight=clampf(d*0.10,0.92,1.8)
	if i>=8:
		var dir=1.0 if i==8 else -1.0
		var r=d*0.335
		# Mirror the arc along with the arrowhead for REVERSE_BACK.
		var axis=0.0 if i==8 else PI
		canvas.draw_arc(mid,r,axis+dir*PI*0.43,axis+dir*PI*1.97,20,col,weight,true)
		var p=mid+Vector2(r*dir,0)
		canvas.draw_colored_polygon(PackedVector2Array([p+Vector2(0,r*0.6),p+Vector2(-r*0.72,-r*0.28),p+Vector2(r*0.72,-r*0.28)]),col)
		return
	var v=Vector2.RIGHT.rotated([5,6,7,4,0,3,2,1][i]*PI/4)
	var point=mid+v*d*0.43
	var tip=mid+v*d*0.07
	var side=v.orthogonal()*d*0.21
	canvas.draw_line(mid-v*d*0.38,tip+v*0.5,col,weight,true)
	canvas.draw_colored_polygon(PackedVector2Array([point,tip+side,tip-side]),col)

func hit(r:Rect2,id:String,value=null,tip=""):
	if r.has_area(): targets.append({"r":r,"id":id,"value":value,"tip":tip})

func target(p:Vector2) -> Dictionary:
	for i in range(targets.size()-1,-1,-1):
		if targets[i].r.has_point(p): return targets[i]
	return {}

func button(r:Rect2,id:String,text="",ico="",state=0,tip="",fs=13):
	var bg=[RAISED,accent,fade(accent,0.16),Color.TRANSPARENT,fade(RAISED,0.5),fade(PINK,0.13)][state]
	var fg=[TXT,DARK,accent,DIM,fade(DIM,0.42),PINK][state]
	if hover==id and state!=4:
		bg=bg.blend(fade(Color.WHITE,0.08))
		if state==3: fg=TXT
	box(r,bg,8,fade(accent,0.34) if state==2 else Color.TRANSPARENT)
	if ico and text:
		var m=font_bold.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
		var start=maxf(4,(r.size.x-m-23)*0.5)
		symbol(Vector2(r.position.x+start+8,r.get_center().y),ico,fg,17)
		label(Rect2(r.position.x+start+23,r.position.y,r.size.x-start-24,r.size.y),text,fs,fg,true)
	elif ico: symbol(r.get_center(),ico,fg,19)
	else: center(r,text,fs,fg,true)
	if state!=4: hit(r,id,null,tip if tip else text)

func _get_tooltip(at_position:Vector2) -> String:
	var t=target(at_position)
	return t.get("tip","") if not compact else ""
