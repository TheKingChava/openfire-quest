## Two separate processes exercise the configured rendezvous service and exchange synthetic packets.
## Modes: direct, relay, private (host candidates), public (server-reflexive candidates).
## Run host: Godot --headless --path . -s tests/internet_peer_test.gd -- host MODE
## Run guest: Godot --headless --path . -s tests/internet_peer_test.gd -- join CODE MODE
extends SceneTree

const SERVER := "wss://godot-rendezvous.productionas.workers.dev"
const Probe = preload("res://tests/internet_rendezvous_probe.gd")
var radio: Probe
var host := false
var linked_id := 0
var failed := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or (args[0] != "host" and (args[0] != "join" or args.size() < 2)):
		printerr("Expected host [MODE] or join CODE [MODE]")
		quit(2)
		return
	host = args[0] == "host"
	var mode := args[1] if host and args.size() > 1 else (args[2] if not host and args.size() > 2 else "direct")
	if mode not in ["direct", "relay", "private", "public"]:
		printerr("Expected candidate mode direct, relay, private, or public")
		quit(2)
		return
	radio = Probe.new()
	radio.candidate_mode = mode
	radio.server = SERVER
	radio.game = "openfire"
	radio.version = "transport-test-" + mode
	radio.attach = false
	root.add_child(radio)
	radio.code_ready.connect(func(code: String) -> void: print("TEST_CODE ", code))
	radio.linked.connect(func(id: int) -> void:
		linked_id = id
		print("TEST_LINKED ", id))
	radio.failed.connect(func(why: String, _detail: Dictionary) -> void:
		printerr("TEST_FAILED ", why)
		failed = true)
	if host:
		radio.host(2)
	else:
		radio.join(args[1])
	_run.call_deferred()


func _run() -> void:
	var deadline := Time.get_ticks_msec() + 45000
	var sent := false
	var got_reply := false
	var finish_at := 0
	while Time.get_ticks_msec() < deadline and not failed:
		if radio.peer:
			radio.peer.poll()
			if linked_id != 0 and not host and not sent:
				_send("hello")
				sent = true
			while radio.peer.get_available_packet_count() > 0:
				var message := radio.peer.get_packet().get_string_from_utf8()
				if host and message == "hello":
					_send("reply")
				elif not host and message == "reply":
					got_reply = true
					_send("ack")
					finish_at = Time.get_ticks_msec() + 4500
				elif host and message == "ack":
					got_reply = true
					finish_at = Time.get_ticks_msec() + 5500
		if got_reply and Time.get_ticks_msec() >= finish_at:
			print("TEST_OK %s exchanged packets" % ("host" if host else "guest"))
			radio.close()
			quit(0)
			return
		await process_frame
	printerr("TEST_FAILED timeout or rendezvous failure")
	radio.close()
	quit(1)


func _send(message: String) -> void:
	radio.peer.set_target_peer(linked_id)
	if radio.peer.put_packet(message.to_utf8_buffer()) != OK:
		failed = true
