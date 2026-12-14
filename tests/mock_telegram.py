"""In-memory Bot API used only in the isolated Compose test project."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json

events = []
updates = []


class Bot(BaseHTTPRequestHandler):
    def do_POST(self):
        raw = self.rfile.read(int(self.headers.get('Content-Length', '0')))
        action = self.path.split('/')[-1]
        result = {"message_id": 17}
        if action == "getUpdates":
            result = [u for u in updates if u["update_id"] >= json.loads(raw)["offset"]]
        elif action == "push":
            updates.append(json.loads(raw))
        elif action == "events":
            result = events
        elif action == "sendPhoto":
            assert b"APPROVED:" in raw and b"REJECTED:" in raw and b"receipt.jpg" in raw
            events.append(action)
        else:
            events.append(action)
        self.send_response(200)
        self.end_headers()
        self.wfile.write(json.dumps({"ok":True,"result":result}).encode())


ThreadingHTTPServer(("0.0.0.0", 8000), Bot).serve_forever()
