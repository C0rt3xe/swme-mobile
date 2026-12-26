@tool
extends RefCounted
var host
var library={}
func _init(app):
	host=app
	var brand=Image.new()
	if OS.has_feature("template"):
		library.swme=load("res://art/app.png")
	elif brand.load_png_from_buffer(FileAccess.get_file_as_bytes("res://art/app.png"))==OK:
		brand.generate_mipmaps()
		library.swme=ImageTexture.create_from_image(brand)
	for k in ["play","pause","start","back","undo","redo","folder","export","plus","minus","x","more","roll","stack","layout","modules","pen","hand","check","music","wave","inspect","pointer","zoom","screen","grid","fx","save","reset","settings","down","trash","turn","event","multi","radar","phase","phase-banner","swme-banner"]:
		if OS.has_feature("android"):
			library[k]=load("res://art/"+k+".svg")
			continue
		var img=Image.new()
		if img.load_svg_from_string(FileAccess.get_file_as_string("res://art/"+k+".svg"))==OK:
			img.generate_mipmaps()
			library[k]=ImageTexture.create_from_image(img)
func texture(k):
	return library.get(k,library["layout"])
func draw(k,p,d,c):
	var sz=Vector2.ONE*d
	host.draw_texture_rect(texture(k),Rect2((p-sz*0.5).round(),sz),false,c)
