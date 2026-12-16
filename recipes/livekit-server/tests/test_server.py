"""Start the packaged server in development mode and call its HTTP health check and API."""

import base64
import hashlib
import hmac
import json
import subprocess
import time
import urllib.error
import urllib.request

URL = "http://127.0.0.1:7880"
KEY, SECRET = "devkey", "secret"  # fixed by `livekit-server --dev`


def b64(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=")


def token(grants):
    now = int(time.time())
    claims = {"iss": KEY, "sub": "test", "nbf": now - 60, "exp": now + 600, "video": grants}
    msg = b64(b'{"alg":"HS256","typ":"JWT"}') + b"." + b64(json.dumps(claims).encode())
    return (msg + b"." + b64(hmac.new(SECRET.encode(), msg, hashlib.sha256).digest())).decode()


def room_service(method, payload):
    request = urllib.request.Request(
        f"{URL}/twirp/livekit.RoomService/{method}",
        data=json.dumps(payload).encode(),
        headers={
            "Content-Type": "application/json",
            "Authorization": "Bearer " + token({"roomCreate": True, "roomList": True}),
        },
    )
    return json.load(urllib.request.urlopen(request, timeout=10))


server = subprocess.Popen(["livekit-server", "--dev", "--bind", "127.0.0.1"])
try:
    for _ in range(60):
        assert server.poll() is None, "livekit-server exited"
        try:
            assert urllib.request.urlopen(URL, timeout=5).read() == b"OK"
            break
        except (urllib.error.URLError, ConnectionError):
            time.sleep(0.5)
    else:
        raise SystemExit("livekit-server does not answer")

    assert room_service("CreateRoom", {"name": "conda"})["name"] == "conda"
    assert [r["name"] for r in room_service("ListRooms", {})["rooms"]] == ["conda"]
finally:
    server.terminate()
    server.wait(30)
print("OK")
