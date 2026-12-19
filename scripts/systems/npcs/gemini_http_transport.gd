class_name GeminiHttpTransport
extends RefCounted
## Production transport for GeminiProvider, built on HTTPRequest.
## Usage:
##   var t := GeminiHttpTransport.new(self)   # self = any Node in the scene tree
##   provider.transport = Callable(t, "send")

var _host: Node


func _init(host: Node) -> void:
	_host = host


func send(url: String, headers: PackedStringArray, body: String, timeout: float) -> Dictionary:
	var req := HTTPRequest.new()
	req.timeout = timeout
	_host.add_child(req)
	var err := req.request(url, headers, HTTPClient.METHOD_POST, body)
	if err != OK:
		req.queue_free()
		return {"ok": false, "status": 0, "body": "", "error": "request failed to start (error %d)" % err}
	var result: Array = await req.request_completed
	req.queue_free()
	var bytes: PackedByteArray = result[3]
	return {
		"ok": int(result[0]) == HTTPRequest.RESULT_SUCCESS,
		"status": int(result[1]),
		"body": bytes.get_string_from_utf8(),
		"error": "HTTPRequest result %d" % int(result[0]),
	}
