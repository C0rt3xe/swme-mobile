@tool
extends RefCounted
## Compare successive song positions, including tempo changes. Never replay a backlog after a seek.
const Core=preload("res://studio/core.gd")
var metro=false
var notes=false
var players=[]
var previous=-1.0
func setup(parent):
	for hz in [1050,1540,730]:
		var player=AudioStreamPlayer.new()
		var pcm=PackedByteArray()
		pcm.resize(2646)
		for i in 1323:
			var t=i/44100.0
			var amp=minf(1.0,i/20.0)*exp(-180*t)*(1.0-i/1323.0)
			pcm.encode_s16(i*2,roundi(sin(TAU*hz*t)*amp*23000))
		var tone=AudioStreamWAV.new()
		tone.mix_rate=44100
		tone.format=AudioStreamWAV.FORMAT_16_BITS
		tone.data=pcm
		player.stream=tone
		parent.add_child(player)
		players.append(player)
func reset():
	previous=-1.0
	for player in players: player.stop()
func hit(index,volume):
	players[index].volume_db=linear_to_db(volume)
	players[index].play()
func advance(doc,now,volume):
	var start=previous
	previous=now
	if not (metro or notes) or volume<=0 or start==now: return 0
	if start<0 or now<start or now-start>0.25: start=now-0.000001
	var result=0
	if metro:
		var beat=floori(doc.beat_at(now))
		if beat>floori(doc.beat_at(start)):
			hit(1 if beat%4==0 else 0,volume)
			result=1
	if notes:
		var lane=doc.data.notes
		var i=lane.bsearch_custom({"time":start},Core.earlier,false)
		if i<lane.size() and lane[i].time<=now:
			hit(2,volume)
			result+=2
	return result
