"""Run a command with a local livekit-server: with_livekit_server.py COMMAND [ARGS...]

Sets the environment variables that the tests of the LiveKit SDKs use. This replaces
livekit/dev-server-action, livekit/token-server-action and the `lk` command of
upstream's CI.
"""

import base64
import hashlib
import hmac
import json
import os
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

# fixed by `livekit-server --dev`
URL, KEY, SECRET = "ws://localhost:7880", "devkey", "secret"
# The first option as upstream's CI. The others are for the tests of data tracks of the C++ SDK:
# * the limit (20) is new in livekit-server 1.14, a test publishes more tracks
# * the server drops packets if it has more than 100 ms of data to send. On a slow machine it
#   can do this in all the frames of 196 kB of some tests, that then never arrive
CONFIG = """
enable_participant_data_blob: true
limit:
  max_data_tracks_per_participant: 0
rtc:
  datachannel_data_track_target_latency: 0s
"""


def b64(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=")


def token(room, identity, **claims):
    now = int(time.time())
    grants = dict(roomJoin=True, room=room, canPublish=True, canSubscribe=True, canPublishData=True,
                  canUpdateOwnMetadata=True)
    claims.update(iss=KEY, sub=identity, nbf=now - 60, exp=now + 36000, video=grants)
    message = b64(b'{"alg":"HS256","typ":"JWT"}') + b"." + b64(json.dumps(claims).encode())
    signature = hmac.new(SECRET.encode(), message, hashlib.sha256).digest()
    return (message + b"." + b64(signature)).decode()


class TokenEndpoint(BaseHTTPRequestHandler):
    """https://docs.livekit.io/frontends/authentication/tokens/endpoint/"""

    def do_POST(self):
        request = json.loads(self.rfile.read(int(self.headers["Content-Length"])) or "{}")
        claims = {"name": request.get("participant_name", ""),
                  "metadata": request.get("participant_metadata", ""),
                  "attributes": request.get("participant_attributes") or {}}
        jwt = token(request.get("room_name") or "room", request.get("participant_identity") or "user", **claims)
        body = json.dumps({"server_url": URL, "participant_token": jwt}).encode()
        self.send_response(201)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


endpoint = ThreadingHTTPServer(("127.0.0.1", 0), TokenEndpoint)
threading.Thread(target=endpoint.serve_forever, daemon=True).start()

env = dict(
    os.environ,
    LIVEKIT_URL=URL,
    LIVEKIT_API_KEY=KEY,
    LIVEKIT_API_SECRET=SECRET,
    # for the C++ SDK, as its scripts/set-test-tokens.sh
    LIVEKIT_TOKEN_A=token("cpp_data_track_test", "cpp-test-a"),
    LIVEKIT_TOKEN_B=token("cpp_data_track_test", "cpp-test-b"),
    LIVEKIT_CREATE_TOKEN_URL=f"http://127.0.0.1:{endpoint.server_port}/createToken",
)

with open("livekit-server.log", "w") as log:
    server = subprocess.Popen(
        # --bind: by default also IPv6, that containers may not have
        ["livekit-server", "--dev", "--bind", "127.0.0.1", "--config-body", CONFIG],
        stdout=log, stderr=subprocess.STDOUT)
    try:
        for _ in range(60):
            try:
                urllib.request.urlopen(URL.replace("ws", "http"), timeout=5)
                break
            except (urllib.error.URLError, ConnectionError):
                time.sleep(0.5)
        else:
            sys.exit("livekit-server does not answer:\n" + open("livekit-server.log").read())
        status = subprocess.call(sys.argv[1:], env=env)
    finally:
        server.terminate()
        server.wait(30)
if status:
    print("End of the log of livekit-server:", *open("livekit-server.log").readlines()[-100:], sep="\n")
sys.exit(status)
