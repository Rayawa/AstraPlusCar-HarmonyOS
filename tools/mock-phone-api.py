#!/usr/bin/env python3
"""Local, hardware-free Phone API fixture. Requires Pillow for synthetic video."""
import argparse
import io
import json
import math
from pathlib import Path
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlsplit
from PIL import Image, ImageDraw

ACTIVITY = json.loads((Path(__file__).parent.parent / "entry/src/main/ets/services/room_activity.json").read_text())
MAP_ID = ACTIVITY["mapId"]


def activity_point(goal):
    if not isinstance(goal, dict) or any(type(goal.get(axis)) not in (int, float) for axis in ("x", "y")):
        return False
    def contains(ring):
        x, y = goal["x"], goal["y"]
        inside = False
        for a, b in zip(ring, ring[1:] + ring[:1]):
            cross = (x - a["x"]) * (b["y"] - a["y"]) - (y - a["y"]) * (b["x"] - a["x"])
            if (abs(cross) < 1e-8 and min(a["x"], b["x"]) - 1e-8 <= x <= max(a["x"], b["x"]) + 1e-8
                    and min(a["y"], b["y"]) - 1e-8 <= y <= max(a["y"], b["y"]) + 1e-8):
                return True
            if (a["y"] > y) != (b["y"] > y) and x < a["x"] + (y - a["y"]) * (b["x"] - a["x"]) / (b["y"] - a["y"]):
                inside = not inside
        return inside

    return contains(ACTIVITY["outer"]) and not any(contains(hole) for hole in ACTIVITY["holes"])


BOOT = "mock-boot"
SOURCES = ("astra", "orange_pi")
LOCK = threading.Lock()
OP = {}
STOPPED = set()
POSE = {"x": 5.5, "y": 2.5, "yaw": 0.0, "age_ms": 0}
SPEED = 40
CONTROL_EPOCH = 0
LOCALIZATION_READY_AT = 0.0
STOP_RESULTS = {}
CAPTURES = {}


def frame(source):
    color = "#163c59" if source == "astra" else "#674923"
    img = Image.new("RGB", (640, 360), color)
    draw = ImageDraw.Draw(img)
    draw.rectangle((32, 32, 608, 328), outline="white", width=4)
    draw.text((55, 55), "SIMULATED CAMERA - " + source.upper(), fill="white")
    draw.text((55, 100), time.strftime("%H:%M:%S"), fill="white")
    data = io.BytesIO()
    img.save(data, format="JPEG", quality=75)
    return data.getvalue()


def expire():
    now = time.monotonic()
    if OP.get("state") not in ("armed", "running"):
        return
    if OP.get("kind") == "patrol" and now > OP["deadline"]:
        OP["state"] = "stopped"
    elif OP.get("kind") == "navigation":
        elapsed = now - OP.get("last_tick", now)
        OP["last_tick"] = now
        step = elapsed * .25 * OP["speed"] / 100
        dx, dy = OP["goal"]["x"] - POSE["x"], OP["goal"]["y"] - POSE["y"]
        distance = math.hypot(dx, dy)
        if distance <= step:
            POSE.update(OP["goal"])
            OP["state"] = "arrived"
        elif step > 0:
            POSE.update(x=POSE["x"] + step * dx / distance, y=POSE["y"] + step * dy / distance,
                        yaw=math.atan2(dy, dx))


def operation():
    value = {key: OP[key] for key in ("operationId", "kind", "state")}
    value.update(controlEpoch=CONTROL_EPOCH, targetSpeed=OP["speed"], updateSequence=OP.get("seq", -1))
    if OP["kind"] == "navigation":
        value.update(goal=OP["goal"], path=[dict(x=POSE["x"], y=POSE["y"]), OP["goal"]], localPath=[])
    return value


class Handler(BaseHTTPRequestHandler):
    def reply(self, data, code=200):
        body = json.dumps(data).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def error(self, message, code=409):
        self.reply({"code": "mock_rejected", "message": message}, code)

    def jpeg(self, data):
        self.send_response(200)
        self.send_header("Content-Type", "image/jpeg")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        url = urlsplit(self.path)
        query = parse_qs(url.query)
        if url.path == "/api/v1/status":
            with LOCK:
                expire()
                camera = {"status": "live", "frame_time": None, "age_ms": 0}
                status = dict(bootId=BOOT, controlEpoch=CONTROL_EPOCH, mode="phone", speed=OP.get("speed", SPEED),
                              moving=OP.get("state") == "running" and OP.get("speed", 40) > 0, controlBusy=OP.get("state") in ("armed", "running"),
                              camera=camera, cameras={source: camera for source in SOURCES},
                              modelReady=True, map={"mapId": MAP_ID, "pose": dict(POSE) if time.monotonic() >= LOCALIZATION_READY_AT else None,
                                                    "obstacles": [], "localizationResetAvailable": True},
                              lidar=dict(status="scanning", health="OK", points=360,
                                         nearest_mm=900, front_nearest_mm=1200,
                                         sector_90_mm=1100, sector_270_mm=900, age_seconds=0))
                if OP:
                    status["autonomy"] = operation()
                    if OP.get("kind") == "patrol" and OP.get("state") == "running" and OP.get("ticks", 0) >= 4:
                        status["detection"] = {"eventId": OP["operationId"] + "-1",
                                               "operationId": OP["operationId"],
                                               "label": "demo", "message": "模拟检测事件"}
            self.reply(status)
        elif url.path == "/api/v1/camera/frame.jpg":
            source = query.get("source", ["astra"])[0]
            if source not in SOURCES:
                self.error("unknown source", 400)
            else:
                self.jpeg(frame(source))
        elif url.path == "/api/v1/camera/stream.mjpg":
            source = query.get("source", ["astra"])[0]
            if source not in SOURCES:
                self.error("unknown source", 400)
                return
            self.send_response(200)
            self.send_header("Content-Type", "multipart/x-mixed-replace; boundary=frame")
            self.end_headers()
            try:
                for _ in range(int(query.get("frames", [12])[0])):
                    jpeg = frame(source)
                    sequence = int(time.monotonic() * 30)
                    self.wfile.write(f"--frame\r\nContent-Type: image/jpeg\r\nContent-Length: {len(jpeg)}\r\nX-Frame-Sequence: {sequence}\r\n\r\n".encode() + jpeg + b"\r\n")
                    self.wfile.flush()
                    time.sleep(1 / 30)
            except (BrokenPipeError, ConnectionResetError):
                pass
        elif url.path.startswith("/api/v1/camera/captures/"):
            data = CAPTURES.get(url.path.rsplit("/", 1)[-1])
            if data is None:
                self.error("capture missing", 404)
            else:
                self.jpeg(data)
        else:
            self.error("unsupported GET", 404)

    def do_POST(self):
        global SPEED, CONTROL_EPOCH, LOCALIZATION_READY_AT
        body = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))) or b"{}")
        path = urlsplit(self.path).path
        with LOCK:
            expire()
            if path == "/api/v1/localization/reset":
                if body.get("bootId") != BOOT or body.get("controlEpoch") != CONTROL_EPOCH:
                    self.error("invalid boot or control epoch")
                    return
                if OP:
                    STOPPED.add(OP["operationId"])
                    OP["state"] = "stopped"
                CONTROL_EPOCH += 1
                LOCALIZATION_READY_AT = time.monotonic() + 2.0
                self.reply(dict(reset=True, controlEpoch=CONTROL_EPOCH))
            elif path.startswith("/api/v1/autonomy/"):
                identifier = body.get("operationId")
                if path.endswith("/stop") and body.get("force") is True:
                    stop_id = body.get("stopId")
                    if stop_id and stop_id in STOP_RESULTS:
                        self.reply(STOP_RESULTS[stop_id])
                        return
                    CONTROL_EPOCH += 1
                    STOPPED.add(identifier)
                    if OP:
                        STOPPED.add(OP["operationId"])
                        OP["state"] = "stopped"
                    result = dict(operationId=identifier or "*", kind=OP.get("kind", ""), state="stopped",
                                  controlEpoch=CONTROL_EPOCH)
                    if stop_id:
                        STOP_RESULTS[stop_id] = result
                    self.reply(result)
                    return
                if body.get("bootId") != BOOT or not identifier:
                    self.error("invalid boot or operation")
                    return
                if path.endswith("/stop"):
                    STOPPED.add(identifier)
                    if OP.get("operationId") == identifier:
                        OP["state"] = "stopped"
                    self.reply({"operationId": identifier, "kind": OP.get("kind", ""), "state": "stopped"})
                    return
                if body.get("controlEpoch", 0) != CONTROL_EPOCH:
                    self.error("control epoch expired")
                    return
                if identifier in STOPPED:
                    self.error("operation already stopped")
                    return
                if "speed" in body and (type(body["speed"]) is not int or not 0 <= body["speed"] <= 100):
                    self.error("invalid speed", 400)
                    return
                if path.endswith("/start"):
                    if time.monotonic() < LOCALIZATION_READY_AT:
                        self.error("localization unavailable", 503)
                        return
                    if OP.get("state") in ("armed", "running"):
                        self.error("operation busy")
                        return
                    if body.get("mapId") != MAP_ID or body.get("kind") not in ("navigation", "patrol"):
                        self.error("invalid map or kind")
                        return
                    goal = body.get("goal")
                    if body["kind"] == "navigation" and (not activity_point(goal)):
                        self.error("目的地不可达")
                        return
                    OP.clear()
                    OP.update(operationId=identifier, kind=body["kind"],
                              state="running" if body["kind"] == "navigation" else "armed",
                              deadline=time.monotonic() + 1.2, goal=goal, ticks=0, speed=body.get("speed", 40),
                              last_tick=time.monotonic(), seq=-1)
                elif path.endswith("/renew") and OP.get("operationId") == identifier:
                    if OP["state"] in ("armed", "running"):
                        OP["state"] = "running"
                        OP["deadline"] = time.monotonic() + 1.2
                        OP["ticks"] += 1
                        if OP["kind"] == "navigation":
                            seq = body.get("seq", OP["seq"] + 1)
                            if seq > OP["seq"]:
                                OP["seq"] = seq
                                OP["speed"] = body.get("speed", OP["speed"])
                else:
                    self.error("unknown operation")
                    return
                self.reply(operation())
            elif path == "/api/v1/camera/captures":
                name = f"mock-{time.time_ns()}.jpg"
                CAPTURES[name] = frame(body.get("source", "astra"))
                self.reply({"captureId": name, "url": "/api/v1/camera/captures/" + name})
            elif path == "/api/v1/control/session":
                if body.get("controlEpoch", 0) != CONTROL_EPOCH or OP.get("state") in ("running", "armed"):
                    self.error("control unavailable")
                    return
                self.reply({"sessionId": "mock-manual", "bootId": BOOT, "leaseMs": 600})
            elif path in ("/api/v1/control/command", "/api/v1/control/renew", "/api/v1/control/stop", "/api/v1/control/speed"):
                if path.endswith("/speed"):
                    SPEED = body["speed"]
                self.reply({"accepted": True, "speed": SPEED, "commandId": body.get("commandId", "")})
            else:
                self.error("unsupported POST", 404)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=18080)
    args = parser.parse_args()
    print(f"Simulated server on {args.host}:{args.port}", flush=True)
    ThreadingHTTPServer((args.host, args.port), Handler).serve_forever()
