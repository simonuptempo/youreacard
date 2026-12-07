class_name InvitesOnline
extends RefCounted
## Invites across the games (the shared "invites" server function): codes you've sent and
## codes you've entered, so nobody has to keep a waiting screen open. Same sign-in and
## retry-once-on-401 as Online.call_fn.

const FN := "/functions/v1/invites"


## online: the Online autoload. game: "gem_heist", "war_and_piece", "dire_straights" or "yass_queen".
static func call_fn(online: Node, action: String, payload: Dictionary = {}) -> Dictionary:
	if not online.signed_in():
		return {"ok": false, "status": 0, "data": null, "error": "Please sign in first."}
	await online._ensure_fresh()
	var body := payload.duplicate()
	body["action"] = action
	var r: Dictionary = await online._http(HTTPClient.METHOD_POST, FN, body)
	if r["status"] == 401 and await online._refresh():
		r = await online._http(HTTPClient.METHOD_POST, FN, body)
	return r
