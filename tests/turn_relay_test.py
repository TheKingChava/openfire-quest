"""Probe the existing rendezvous service's TURN relay; no credentials or addresses are printed."""

import base64
import hashlib
import hmac
import ipaddress
import json
import os
import socket
import ssl
import struct
import urllib.parse

MAGIC = 0x2112A442


def exact(f, count):
    data = b""
    while len(data) < count:
        part = f.read(count - len(data))
        if not part:
            raise RuntimeError("unexpected stream close")
        data += part
    return data


def room(path):
    raw = socket.create_connection(("godot-rendezvous.productionas.workers.dev", 443), 15)
    tls = ssl.create_default_context().wrap_socket(raw, server_hostname="godot-rendezvous.productionas.workers.dev")
    key = base64.b64encode(os.urandom(16)).decode()
    request = (f"GET {path} HTTP/1.1\r\nHost: godot-rendezvous.productionas.workers.dev\r\n"
               f"Upgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: {key}\r\n"
               "Sec-WebSocket-Version: 13\r\n\r\n")
    tls.sendall(request.encode())
    stream = tls.makefile("rb")
    if b" 101 " not in stream.readline():
        raise RuntimeError("websocket upgrade rejected")
    while stream.readline() not in (b"\r\n", b""):
        pass
    h = exact(stream, 2)
    if h[0] != 0x81:
        raise RuntimeError("expected an unfragmented text frame")
    length = h[1] & 127
    if length == 126:
        length = struct.unpack("!H", exact(stream, 2))[0]
    elif length == 127:
        length = struct.unpack("!Q", exact(stream, 8))[0]
    if h[1] & 128:
        raise RuntimeError("unexpected masked server frame")
    return tls, json.loads(exact(stream, length))


def attr(kind, value):
    return struct.pack("!HH", kind, len(value)) + value + b"\0" * ((-len(value)) % 4)


def parse(packet):
    fields = {}
    length = struct.unpack_from("!H", packet, 2)[0]
    i = 20
    while i < 20 + length:
        typ, size = struct.unpack_from("!HH", packet, i)
        fields[typ] = packet[i + 4:i + 4 + size]
        i += 4 + ((size + 3) & ~3)
    return fields


def xor_address(address):
    ip, port = address
    bits = int.from_bytes(socket.inet_aton(ip), "big") ^ MAGIC
    return struct.pack("!BBHI", 0, 1, port ^ (MAGIC >> 16), bits)


def unpack_address(value):
    _, family, port, ip = struct.unpack("!BBHI", value)
    if family != 1:
        raise RuntimeError("not IPv4")
    return socket.inet_ntoa(struct.pack("!I", ip ^ MAGIC)), port ^ (MAGIC >> 16)


def packet(typ, attrs, username=None, password=None, realm=None, nonce=None):
    txid = os.urandom(12)
    if username is not None:
        attrs += attr(0x0006, username.encode()) + attr(0x0014, realm) + attr(0x0015, nonce)
        header = struct.pack("!HHI12s", typ, len(attrs) + 24, MAGIC, txid)
        key = hashlib.md5(username.encode() + b":" + realm + b":" + password.encode()).digest()
        attrs += attr(0x0008, hmac.new(key, header + attrs, hashlib.sha1).digest())
    return struct.pack("!HHI12s", typ, len(attrs), MAGIC, txid) + attrs, txid


def transaction(sock, typ, attrs, auth=None):
    request, txid = packet(typ, attrs, *(auth or ()))
    sock.send(request)
    while True:
        response = sock.recv(65535)
        if len(response) >= 20 and response[8:20] == txid:
            response_type = struct.unpack_from("!H", response)[0]
            fields = parse(response)
            code = fields.get(0x0009, b"")
            status = (code[2] * 100 + code[3]) if len(code) >= 4 else 0
            return response_type, fields, status


def allocate(ice):
    server = next(s for s in ice if any(u.startswith("turn:") and "transport=tcp" not in u for u in s["urls"]))
    url = next(u for u in server["urls"] if u.startswith("turn:") and "transport=tcp" not in u)
    parsed = urllib.parse.urlsplit("//" + url[5:])
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    sock.settimeout(8)
    sock.connect((parsed.hostname, parsed.port or 3478))
    attrs = attr(0x0019, b"\x11\0\0\0")
    _, challenge, status = transaction(sock, 0x0003, attrs)
    if status != 401:
        raise RuntimeError(f"unexpected TURN challenge status {status}")
    auth = (server["username"], server["credential"], challenge[0x0014], challenge[0x0015])
    typ, result, status = transaction(sock, 0x0003, attrs, auth)
    if typ != 0x0103:
        raise RuntimeError(f"TURN allocation failed status {status}")
    return sock, auth, unpack_address(result[0x0016])


def permit(sock, auth, address):
    typ, _, status = transaction(sock, 0x0008, attr(0x0012, xor_address(address)), auth)
    if typ != 0x0108:
        raise RuntimeError(f"TURN peer permission failed status {status}")


def send(sock, address, data):
    msg, _ = packet(0x0016, attr(0x0012, xor_address(address)) + attr(0x0013, data))
    sock.send(msg)


def receive(sock, expected):
    while True:
        response = sock.recv(65535)
        if len(response) >= 20 and struct.unpack_from("!H", response)[0] == 0x0017:
            if parse(response).get(0x0013) != expected:
                raise RuntimeError("unexpected TURN payload")
            return


def main():
    sockets = []
    try:
        host_ws, host = room("/v1/openfire/host?version=turn-diagnostic&players=2")
        sockets.append(host_ws)
        guest_ws, guest = room("/v1/openfire/join/" + host["code"] + "?version=turn-diagnostic")
        sockets.append(guest_ws)
        a, auth_a, addr_a = allocate(host["ice"])
        sockets.append(a)
        b, auth_b, addr_b = allocate(guest["ice"])
        sockets.append(b)
        print("Both service-issued credentials allocated UDP relays", flush=True)
        local_address = a.getsockname()
        if ipaddress.ip_address(local_address[0]).is_private:
            typ, _, status = transaction(a, 0x0008, attr(0x0012, xor_address(local_address)), auth_a)
            print("Local private-address permission status:", "accepted" if typ == 0x0108 else status, flush=True)
        else:
            print("Local address is not private; private permission check skipped", flush=True)
        permit(a, auth_a, addr_b)
        permit(b, auth_b, addr_a)
        print("Both relay-to-relay permissions accepted", flush=True)
        send(a, addr_b, b"probe-a")
        receive(b, b"probe-a")
        send(b, addr_a, b"probe-b")
        receive(a, b"probe-b")
        print("TURN relay-to-relay synthetic payloads exchanged in both directions", flush=True)
    finally:
        for sock in sockets:
            sock.close()


try:
    main()
except Exception as exc:
    print("TURN diagnostic failed:", type(exc).__name__)
    raise SystemExit(1)
