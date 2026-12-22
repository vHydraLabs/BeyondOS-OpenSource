"""The same origin and authentication checks apply to HTTP and WebSockets."""
import asyncio
import unittest

from aiohttp import ClientSession, WSServerHandshakeError
from aiohttp.test_utils import TestServer

from web_gateway import Gateway, COOKIE


class RemoteTests(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        async def framebuffer(reader, writer):
            try:
                writer.write(b"RFB 003.008\n")
                await writer.drain()
                while data := await reader.read(100):
                    writer.write(data)
                    await writer.drain()
            finally:
                writer.close()
        self.tcp = await asyncio.start_server(framebuffer, "127.0.0.1", 0)
        self.gateway = Gateway("preview-key", self.tcp.sockets[0].getsockname()[1])
        self.server = TestServer(self.gateway.app())
        await self.server.start_server()
        self.headers = {"Host": "beyond-test.trycloudflare.com", "Origin": "https://beyond-test.trycloudflare.com",
                        "X-Forwarded-Proto": "https"}
        self.http = ClientSession(headers=self.headers)
        self.url = self.server.make_url

    async def asyncTearDown(self):
        await self.http.close()
        await self.server.close()
        self.tcp.close()
        await self.tcp.wait_closed()

    async def login(self):
        response = await self.http.post(self.url("/session"), data={"password": "preview-key"}, allow_redirects=False)
        self.assertEqual(response.status, 303)
        cookie = response.cookies[COOKIE]
        self.assertTrue(cookie["secure"] and cookie["httponly"])
        self.assertEqual(cookie["samesite"], "Strict")
        self.http.headers["Cookie"] = COOKIE + "=" + cookie.value

    async def test_block_unauthenticated(self):
        for path in ("/", "/vnc.html?autoconnect=1"):
            response = await self.http.get(self.url(path))
            self.assertIn("Clave de acceso", await response.text())
            self.assertIn("no-store", response.headers["Cache-Control"])
        response = await self.http.get(self.url("/core/rfb.js"))
        self.assertEqual(response.status, 401)
        with self.assertRaises(WSServerHandshakeError) as blocked:
            await self.http.ws_connect(self.url("/websockify"))
        self.assertEqual(blocked.exception.status, 401)

    async def test_wrong_key_or_origin(self):
        response = await self.http.post(self.url("/session"), data={"password": "wrong"}, allow_redirects=False)
        self.assertNotIn(COOKIE, response.cookies)
        self.assertEqual(response.headers["Location"], "/?error=1")
        response = await self.http.get(self.url("/"), headers={"X-Forwarded-Proto": "http"})
        self.assertEqual(response.status, 403)
        await self.login()
        with self.assertRaises(WSServerHandshakeError) as blocked:
            await self.http.ws_connect(self.url("/websockify"), origin="https://other.example")
        self.assertEqual(blocked.exception.status, 403)
        for path in ("/main.py", "/session.db", "/core/../main.py", "/vnc_auto.html"):
            self.assertEqual((await self.http.get(self.url(path))).status, 404)

    async def test_authenticated_preview_and_logout(self):
        await self.login()
        self.assertIn("Pantalla de BeyondOS", await (await self.http.get(self.url("/"))).text())
        for path in ("/beyond.css", "/core/rfb.js", "/desktop.js", "/wallpaper.jpg"):
            response = await self.http.get(self.url(path))
            self.assertEqual(response.status, 200, path)
            await response.read()
        socket = await self.http.ws_connect(self.url("/websockify"), protocols=("binary",))
        self.assertEqual(await socket.receive_bytes(timeout=2), b"RFB 003.008\n")
        await socket.send_bytes(b"keyboard")
        self.assertEqual(await socket.receive_bytes(timeout=2), b"keyboard")
        leave = asyncio.create_task(self.http.post(self.url("/logout"), allow_redirects=False))
        await socket.receive(timeout=3)
        self.assertTrue(socket.closed)
        self.assertEqual((await leave).status, 303)
        with self.assertRaises(WSServerHandshakeError):
            await self.http.ws_connect(self.url("/websockify"))


if __name__ == "__main__":
    unittest.main()
