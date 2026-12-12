class_name DSOnline
extends RefCounted
## Dire Straights's own server function, called with the shared sign-in (the Online autoload).
## Kept here so the shared online.gd doesn't change: same retry-once-on-401 as Online.call_fn.

const FN := "/functions/v1/dire-straights"

## The online game the table should open (set just before going to the game scene).
static var game_id := ""


## online: the Online autoload. Returns {"ok", "status", "data", "error"} like Online.call_fn.
static func call_fn(online: Node, action: String, payload: Dictionary = {}) -> Dictionary:
	if not online.signed_in():
		return {"ok": false, "status": 0, "data": null, "error": "Please sign in first."}
	await online._ensure_fresh()
	var body := payload.duplicate()
	body["action"] = action
	var r: Dictionary = await online._http(HTTPClient.METHOD_POST, FN, body)
	if r["status"] == 401 and await online._refresh():
		r = await online._http(HTTPClient.METHOD_POST, FN, body)
	if r["ok"] and action in ["act", "resign"]:
		var push = online.get_node_or_null("/root/Push")
		if push:
			push.soon_badge()   # your turn may be over: the icon number drops now
	return r
