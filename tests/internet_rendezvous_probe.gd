## Test-only candidate filter, without printing addresses or credentials.
extends "res://addons/rendezvous/rendezvous.gd"

var candidate_mode := "direct"


func _candidate_type(candidate: String) -> String:
	var parts := candidate.split(" ", false)
	var index := parts.find("typ")
	return parts[index + 1] if index >= 0 and index + 1 < parts.size() else "unknown"


func _address_scope(candidate: String) -> String:
	var parts := candidate.split(" ", false)
	if parts.size() < 5:
		return "unknown"
	var ip := parts[4]
	if ip.contains(":"):
		if ip == "::1":
			return "loopback"
		if ip.to_lower().begins_with("fe80:") or ip.to_lower().begins_with("fc") or ip.to_lower().begins_with("fd"):
			return "private-or-link-local"
		return "other-ipv6"
	var octets := ip.split(".")
	if octets.size() != 4 or not octets[0].is_valid_int() or not octets[1].is_valid_int():
		return "hostname"
	var a := int(octets[0])
	var b := int(octets[1])
	if a == 127:
		return "loopback"
	if a == 10 or (a == 172 and b >= 16 and b <= 31) or (a == 192 and b == 168) or (a == 169 and b == 254):
		return "private-or-link-local"
	return "other-ipv4"


func _allowed(candidate: String, direction: String) -> bool:
	var kind := _candidate_type(candidate)
	var scope := _address_scope(candidate)
	var allowed := false
	match candidate_mode:
		"relay":
			allowed = kind == "relay"
		"direct":
			allowed = kind in ["host", "srflx", "prflx"]
		"private":
			allowed = kind == "host" and scope in ["private-or-link-local", "loopback"]
		"public":
			allowed = kind == "srflx" and scope in ["other-ipv4", "other-ipv6"]
	print("TEST_CANDIDATE ", direction, " type=", kind, " scope=", scope, " allowed=", allowed)
	return allowed


func _filtered_sdp(sdp: String, direction: String) -> String:
	var kept := PackedStringArray()
	for line in sdp.split("\n"):
		if line.begins_with("a=candidate:") and not _allowed(line.trim_prefix("a="), direction):
			continue
		kept.append(line)
	return "\n".join(kept)


func _link(id: int) -> void:
	var conn := WebRTCPeerConnection.new()
	conn.initialize({"iceServers": _ice})
	conn.session_description_created.connect(func(type: String, sdp: String) -> void:
		conn.set_local_description(type, sdp)
		_send({"t": type, "to": id, "sdp": _filtered_sdp(sdp, "local-sdp")}))
	conn.ice_candidate_created.connect(func(media: String, index: int, name: String) -> void:
		if _allowed(name, "local"):
			_send({"t": "candidate", "to": id, "media": media, "index": index, "name": name}))
	_links[id] = conn
	peer.add_peer(conn, id)


func _on_message(msg: Dictionary) -> void:
	var kind := str(msg.get("t", ""))
	if kind == "candidate" and not _allowed(str(msg.get("name", "")), "remote"):
		return
	if kind in ["offer", "answer"]:
		msg = msg.duplicate()
		msg["sdp"] = _filtered_sdp(str(msg.get("sdp", "")), "remote-sdp")
	super._on_message(msg)
