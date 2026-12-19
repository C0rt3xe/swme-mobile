extends RefCounted
## The host resolves once, then pins a public IPv4 address and verifies TLS for the original hostname.
var client=HTTPClient.new()
var id=""
var digest=""
var host_name=""
var path=""
var worker
var until=0
var lookup=-1
var sent=false
var checked=false
var body=PackedByteArray()
var done=false
var result={"op":"getJSON","ok":false,"error":"Запрос остановлен"}

static func endpoint(url):
	if not url is String or url.length()>240 or not RegEx.create_from_string("^https://[a-z0-9.-]+/[a-zA-Z0-9_./~-]*$").search(url) or url.strip_edges()!=url: return false
	var host=url.get_slice("/",2)
	var labels=host.split(".")
	if host.length()>180 or labels.size()<2 or labels[-1] in ["local","internal","localhost","lan","home","arpa","onion","test","invalid"]: return false
	if not RegEx.create_from_string("^[a-z]{2,}$").search(labels[-1]): return false
	var pattern=RegEx.create_from_string("^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$")
	for label in labels:
		if not pattern.search(label): return false
	for part in url.substr(8+host.length()).split("/"):
		if part=="." or part=="..":return false
	return true
static func public_ip(addr):
	if not addr is String or not addr.is_valid_ip_address() or ":" in addr: return false
	var q=addr.split(".")
	if q.size()!=4:return false
	var a=int(q[0])
	var b=int(q[1])
	if a in [0,10,127] or a>=224: return false
	if a==169 and b==254 or a==100 and b>=64 and b<=127 or a==172 and b>=16 and b<=31: return false
	if a==192 and b in [0,2,88,168]: return false
	if a==198 and b in [18,19,51] or a==203 and b==0: return false
	return true

func start(w,url):
	worker=weakref(w)
	id=w.owner_id
	digest=w.security_tag
	host_name=url.get_slice("/",2)
	path=url.substr(8+host_name.length())
	until=Time.get_ticks_msec()+5000
	lookup=IP.resolve_hostname_queue_item(host_name,IP.TYPE_IPV4)
	if lookup<0: end("Ошибка DNS")
func end(reason):
	if lookup>=0: IP.erase_resolve_item(lookup)
	lookup=-1
	client.close()
	done=true
	result.error=reason
	result.ok=reason==""
func tick():
	if done:return
	if Time.get_ticks_msec()>until:
		end("Превышены 5 секунд")
		return
	if lookup>=0:
		var status=IP.get_resolve_item_status(lookup)
		if status==IP.RESOLVER_STATUS_WAITING: return
		if status!=IP.RESOLVER_STATUS_DONE:
			end("Адрес недоступен")
			return
		var addr=IP.get_resolve_item_address(lookup)
		IP.erase_resolve_item(lookup)
		lookup=-1
		if not public_ip(addr):
			end("Локальный адрес запрещён")
			return
		if client.connect_to_host(addr,443,TLSOptions.client(null,host_name))!=OK: end("Ошибка TLS")
		return
	if client.poll()!=OK:
		end("Соединение недоступно")
		return
	match client.get_status():
		HTTPClient.STATUS_CONNECTED:
			if not sent:
				sent=true
				if client.request(HTTPClient.METHOD_GET,path,PackedStringArray(["Host: "+host_name,"Accept: application/json","Accept-Encoding: identity","Cache-Control: no-store"]))!=OK: end("Ошибка GET")
			elif checked:
				var parser=JSON.new()
				var raw=body.get_string_from_utf8()
				if raw.to_utf8_buffer()!=body or parser.parse(raw)!=OK: end("Неверный JSON")
				else:
					result.data=parser.data
					end("")
			else: end("Пустой ответ")
		HTTPClient.STATUS_BODY:
			if not checked:
				checked=true
				var mime=""
				for line in client.get_response_headers():
					if line.to_lower().begins_with("content-type:"): mime=line.substr(13).split(";")[0].strip_edges().to_lower()
				if client.get_response_code()!=200 or mime!="application/json" or client.get_response_body_length()>65536:
					end("Требуется JSON до 64 КиБ без перенаправления")
					return
			body.append_array(client.read_response_body_chunk())
			if body.size()>65536: end("Лимит ответа 64 КиБ")
		HTTPClient.STATUS_RESOLVING,HTTPClient.STATUS_CONNECTING,HTTPClient.STATUS_REQUESTING: pass
		_: end("Ошибка соединения")
