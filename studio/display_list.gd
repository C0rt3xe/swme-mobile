@tool
extends Control
## Only whitelisted drawing primitives. The parent clips every draw to its panel.
const Core=preload("res://studio/core.gd")
var host
var ops=[]
var cache={}
func vector(a,lo,hi):
	if not a is Array or a.size()<lo or a.size()>hi: return false
	for n in a:
		if not Core.number(n) or absf(n)>1000000: return false
	return true
func accept_frame(list):
	if not list is Array or list.size()>12000: return false
	var count=0
	var gradients=0
	for a in list:
		if not a is Array or a.size()<6 or a[0] not in ["r","c","p","t","i"] or not Core.number(a[2]): return false
		if a[3]!=null and not vector(a[3],4,5): return false
		if a[1] is Dictionary:
			gradients+=1
			if gradients>800 or not a[1].get("stops") is Array or a[1].stops.size()>24 or not vector(a[1].get("v"),4,6): return false
			for st in a[1].stops:
				if not st is Array or st.size()!=2 or not Core.number(st[0]) or not st[1] is String: return false
		elif not a[1] is String or a[1].length()>80: return false
		if not vector(a[4],2,8192): return false
		var n=a[4].size()
		count+=n
		match a[0]:
			"r":
				if n!=5: return false
			"c":
				if n!=3: return false
			"p":
				if n%2 or n<4: return false
			"i":
				if n!=3 or not a[5] is String or not host.art.library.has(a[5]): return false
				continue
			"t":
				if a.size()!=12 or not a[5] is String or not Core.number(a[6]) or not Core.number(a[11]) or a[5].length()>512 or not a[7] is bool or not a[8] is bool or not a[9] is String or not a[10] is String: return false
				count+=a[5].length()
				continue
		if not Core.number(a[5]): return false
	if count>110000: return false
	ops=list
	queue_redraw()
	return true

func tint(s,alpha=1.0):
	if not s is String: return Color.TRANSPARENT
	if not cache.has(s):
		if cache.size()>600: cache.clear()
		var c=Color.from_string(s,Color.TRANSPARENT)
		if s.begins_with("rgba("):
			var p=s.trim_prefix("rgba(").trim_suffix(")").split(",")
			if p.size()==4: c=Color(p[0].to_float()/255,p[1].to_float()/255,p[2].to_float()/255,p[3].to_float())
		cache[s]=c.clamp()
	var color=cache[s]
	color.a*=clampf(alpha,0,1)
	return color

func color_at(stops,t,alpha):
	if not stops: return Color.TRANSPARENT
	var last=stops[0]
	for stop in stops:
		if t<=stop[0]: return tint(last[1],alpha).lerp(tint(stop[1],alpha),clampf((t-last[0])/maxf(0.001,stop[0]-last[0]),0,1))
		last=stop
	return tint(last[1],alpha)

func _draw():
	var region=Rect2(Vector2.ZERO,size)
	for op in ops:
		var b=op[4]
		var area=region
		if op[3]!=null:
			var a=op[3]
			area=area.intersection(Rect2(a[0],a[1],a[2],a[3]))
			if not area.has_area(): continue
		var gradient=op[1] is Dictionary
		var c=color_at(op[1].stops,0.5,op[2]) if gradient else tint(op[1],op[2])
		var pos=Vector2(b[0],b[1])
		var width=clampf(op[5],0,32) if op[0] not in ["t","i"] else 0.0
		match op[0]:
			"r":
				var r=Rect2(pos,Vector2(b[2],b[3])).intersection(area)
				if not r.has_area(): continue
				if gradient and r.size.y>16 and r.size.x>10:
					var v=op[1].v
					if v.size()==6:
						var center=Vector2(v[3],v[4])
						for i in range(24,0,-1):
							var col=color_at(op[1].stops,i/24.0,op[2])
							col.a*=0.12
							draw_circle(center,clampf(v[5],0,3000)*i/24.0,col)
					else:
						for i in 40:
							var y=r.position.y+r.size.y*i/40.0
							draw_rect(Rect2(r.position.x,y,r.size.x,r.size.y/40+0.45),color_at(op[1].stops,i/40.0,op[2]))
				elif b[4]>=1 and r.size.x>2 and r.size.y>2:
					var style=StyleBoxFlat.new()
					style.bg_color=c if not width else Color.TRANSPARENT
					style.set_corner_radius_all(clampi(roundi(b[4]),1,96))
					if width:
						style.border_color=c
						style.set_border_width_all(maxi(1,roundi(width)))
					draw_style_box(style,r)
				else: draw_rect(r,c,width==0,-1.0 if width==0 else width,true)
			"c":
				var rad=clampf(b[2],0,4000)
				if area.grow(rad).has_point(pos) and rad>0:
					draw_circle(pos,rad,c,width==0,-1.0 if width==0 else width,true)
			"i":
				var d=clampf(b[2]*1.05,5,88)
				draw_texture_rect(host.art.texture(op[5]),Rect2((pos-Vector2.ONE*d*0.5).round(),Vector2.ONE*d),false,c)
			"t":
				var font:Font
				var sp=host.spectrum
				if op[8]: font=sp.mono_bold if op[7] else sp.mono
				else: font=sp.bold if op[7] else sp.regular
				var fs=clampi(roundi(op[6]),6,100)
				var wid=minf(font.get_string_size(op[5],HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x,op[11])
				if op[9]=="center": pos.x-=wid*0.5
				elif op[9] in ["end","right"]: pos.x-=wid
				if op[10]=="middle": pos.y+=(font.get_ascent(fs)-font.get_descent(fs))*0.5
				elif op[10]=="top": pos.y+=font.get_ascent(fs)
				if pos.y>=area.position.y-1 and pos.y<area.end.y+fs and wid>0 and area.end.x>pos.x and pos.x>=area.position.x-2:
					draw_string(font,pos.round(),op[5],HORIZONTAL_ALIGNMENT_LEFT,minf(area.end.x-pos.x,wid+1),fs,c)
			"p":
				var pts=PackedVector2Array()
				for i in range(0,b.size(),2):
					var pt=Vector2(b[i],b[i+1]).clamp(area.position,area.end)
					if not pts or pts[-1]!=pt: pts.append(pt)
				if pts.size()<2: continue
				if width:
					draw_polyline(pts,c,maxf(0.55,width),true)
				elif pts.size()>=3 and pts.size()<=512:
					if pts[-1]==pts[0]: pts.resize(pts.size()-1)
					if pts.size()>=3 and Geometry2D.triangulate_polygon(pts).size(): draw_colored_polygon(pts,c)
