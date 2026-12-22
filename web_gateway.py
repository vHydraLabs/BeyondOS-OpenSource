"""Loopback VNC bridge for the BeyondOS Docker preview. Never serves the project directory."""
import asyncio
from collections import deque
import hmac
import ipaddress
import os
from pathlib import Path
import re
import secrets
import time
from urllib.parse import urlsplit

from aiohttp import web, WSMsgType

PUBLIC = Path(__file__).resolve().with_name("web")
NOVNC = Path("/usr/share/novnc")
COOKIE = "__Host-beyondos"
SESSION_SECONDS = 6 * 3600


class Gateway:
    def __init__(self, secret=None, vnc_port=5900):
        self.secret = secret
        self.sessions = {}
        self.connections = {}
        self.attempts = {}
        self.vnc_port = vnc_port

    @property
    def remote(self):
        return bool(self.secret)

    def authenticated(self, request):
        if not self.remote:
            return True
        key = request.cookies.get(COOKIE, "")
        return self.sessions.get(key, 0) > time.monotonic()

    @staticmethod
    def local_host(host):
        """Sin contraseña solo se sirve a la red local: localhost, IP privada o nombre .local."""
        name = re.sub(r":\d{1,5}$", "", host).strip("[]")
        if name == "localhost" or name.endswith(".local"):
            return True
        try:
            ip = ipaddress.ip_address(name)
        except ValueError:
            return False
        return ip.is_loopback or ip.is_private

    @staticmethod
    def local_client(remote):
        try:
            ip = ipaddress.ip_address(remote or "")
        except ValueError:
            return False
        return ip.is_loopback or ip.is_private

    @web.middleware
    async def guard(self, request, handler):
        host = request.headers.get("Host", "").lower()
        if self.remote:
            if (request.headers.get("X-Forwarded-Proto", "") != "https"
                    or not re.fullmatch(r"[a-z0-9-]{1,63}\.trycloudflare\.com", host)):
                raise web.HTTPForbidden()
        elif not self.local_host(host) or not self.local_client(request.remote):
            raise web.HTTPForbidden()
        if request.method == "POST" or request.path == "/websockify":
            origin = urlsplit(request.headers.get("Origin", ""))
            if origin.netloc.lower() != host or origin.scheme != ("https" if self.remote else "http"):
                raise web.HTTPForbidden()
        return await handler(request)

    async def headers(self, request, response):
        response.headers["Cache-Control"] = "no-store"
        response.headers["X-Content-Type-Options"] = "nosniff"
        response.headers["X-Frame-Options"] = "DENY"
        response.headers["Referrer-Policy"] = "no-referrer"
        response.headers["Permissions-Policy"] = "camera=(), microphone=(), geolocation=()"
        response.headers["Content-Security-Policy"] = (
            "default-src 'self'; frame-ancestors 'none'; object-src 'none'; base-uri 'none'; "
            "script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; "
            "form-action 'self'; connect-src 'self' " +
            ("wss://" if self.remote else "ws://") + request.host +
            "; font-src 'self'")

    async def start(self, request):
        return web.FileResponse(PUBLIC / ("desktop.html" if self.authenticated(request) else "login.html"))

    async def asset(self, request):
        name = request.match_info["name"]
        if name == "wallpaper.jpg":
            return web.FileResponse(PUBLIC.parent / name)
        return web.FileResponse(PUBLIC / name)

    async def novnc(self, request):
        if not self.authenticated(request):
            raise web.HTTPUnauthorized()
        name = request.match_info["module"]
        path = (NOVNC / name).resolve()
        if path.is_relative_to(NOVNC) and path.is_file() and path.suffix == ".js":
            return web.FileResponse(path, headers={"Content-Type": "text/javascript"})
        raise web.HTTPNotFound()

    async def login(self, request):
        if not self.remote:
            raise web.HTTPNotFound()
        try:
            address = str(ipaddress.ip_address(request.headers.get("CF-Connecting-IP", request.remote)))
        except ValueError:
            address = "client"
        now = time.monotonic()
        self.attempts = {key: items for key, items in self.attempts.items() if items and items[-1] > now-60}
        if len(self.attempts) > 2048:
            raise web.HTTPTooManyRequests()
        failures = self.attempts.setdefault(address, deque(maxlen=8))
        if len(failures) >= 8 and failures[0] > now - 60:
            raise web.HTTPTooManyRequests(text="Espera un minuto antes de volver a intentarlo.")
        form = await request.post()
        password = str(form.get("password", "")).strip().encode()
        if not hmac.compare_digest(self.secret.encode(), password):
            failures.append(now)
            raise web.HTTPSeeOther(location="/?error=1")
        self.sessions = {key: until for key, until in self.sessions.items() if until > now}
        token = secrets.token_urlsafe(32)
        self.sessions[token] = now + SESSION_SECONDS
        response = web.HTTPSeeOther(location="/")
        response.set_cookie(COOKIE, token, max_age=SESSION_SECONDS, httponly=True, secure=True,
                            samesite="Strict", path="/")
        raise response

    async def logout(self, request):
        token = request.cookies.get(COOKIE, "")
        self.sessions.pop(token, None)
        for channel, owner in list(self.connections.items()):
            if owner == token and token:
                await channel.close()
        response = web.HTTPSeeOther(location="/")
        response.set_cookie(COOKIE, "", max_age=0, secure=True, httponly=True, samesite="Strict", path="/")
        raise response

    async def bridge(self, request):
        if not self.authenticated(request):
            raise web.HTTPUnauthorized()
        if len(self.connections) >= 8:
            raise web.HTTPServiceUnavailable()
        socket = web.WebSocketResponse(protocols=("binary",), max_msg_size=2**20,
                                       heartbeat=25, compress=False)
        if not socket.can_prepare(request):
            raise web.HTTPBadRequest()
        try:
            reader, writer = await asyncio.wait_for(asyncio.open_connection("127.0.0.1", self.vnc_port), 3)
        except (OSError, asyncio.TimeoutError):
            raise web.HTTPServiceUnavailable()
        token = request.cookies.get(COOKIE, "")
        self.connections[socket] = token
        tasks = []

        async def to_vnc():
            async for message in socket:
                if message.type != WSMsgType.BINARY:
                    break
                writer.write(message.data)
                await writer.drain()

        async def to_browser():
            while packet := await reader.read(65536):
                await socket.send_bytes(packet)

        try:
            await socket.prepare(request)
            tasks = [asyncio.create_task(to_vnc()), asyncio.create_task(to_browser())]
            duration = max(0, self.sessions.get(token, 0) - time.monotonic()) if self.remote else None
            await asyncio.wait(tasks, timeout=duration, return_when=asyncio.FIRST_COMPLETED)
        finally:
            self.connections.pop(socket, None)
            for task in tasks:
                task.cancel()
            await asyncio.gather(*tasks, return_exceptions=True)
            writer.close()
            await socket.close()
        return socket

    async def close(self, _app):
        await asyncio.gather(*(channel.close() for channel in list(self.connections)), return_exceptions=True)

    def app(self):
        app = web.Application(middlewares=[self.guard], client_max_size=2048)
        app.on_response_prepare.append(self.headers)
        app.on_shutdown.append(self.close)
        app.add_routes([
            web.get("/", self.start), web.get("/vnc.html", self.start),
            web.post("/session", self.login), web.post("/logout", self.logout),
            web.get("/websockify", self.bridge),
            web.get(r"/{name:desktop\.js|login\.js|beyond\.css|wallpaper\.jpg}", self.asset),
            web.get(r"/{module:(?:core|vendor)/[a-zA-Z0-9_/.-]+\.js}", self.novnc),
        ])
        return app


def main():
    remote = os.environ.get("BEYOND_WEB_REMOTE") == "1"
    key = None
    if remote:
        key = secrets.token_urlsafe(15)
        path = Path(os.environ["XDG_RUNTIME_DIR"]) / "access-key"
        path.unlink(missing_ok=True)
        # Se crea ya con 0600: no hay ventana donde otro usuario pueda leerla.
        with os.fdopen(os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "w") as file:
            file.write(key + "\n")
    gateway = Gateway(key)
    # Remote mode shares only the network namespace with cloudflared.
    web.run_app(gateway.app(), host="127.0.0.1" if remote else "0.0.0.0", port=6080,
                access_log=None, print=None)


if __name__ == "__main__":
    main()
