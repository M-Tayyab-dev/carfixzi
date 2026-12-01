"""Thread-free ASGI -> WSGI bridge for PythonAnywhere.

PythonAnywhere serves web apps through uWSGI, which only speaks WSGI and does
not run background threads, so adapters like a2wsgi (which drive the event
loop from a helper thread) hang. This bridge runs each request on its own
event loop in the worker thread. It buffers the whole response, which is fine
for this API (no streaming or websockets).

PythonAnywhere WSGI file (/var/www/<user>_pythonanywhere_com_wsgi.py):

    import os, sys
    path = '/home/<user>/carfixzi/backend'
    if path not in sys.path:
        sys.path.insert(0, path)
    os.chdir(path)
    from pa_wsgi import application
"""
import asyncio
from http import HTTPStatus

from app.main import app as asgi_app


def _status_line(code: int) -> str:
    try:
        return f"{code} {HTTPStatus(code).phrase}"
    except ValueError:
        return f"{code} Unknown"


def application(environ, start_response):
    try:
        length = int(environ.get("CONTENT_LENGTH") or 0)
    except ValueError:
        length = 0
    body = environ["wsgi.input"].read(length) if length > 0 else b""

    headers = []
    for key, value in environ.items():
        if key.startswith("HTTP_"):
            name = key[5:].replace("_", "-").lower()
            headers.append((name.encode("latin-1"), value.encode("latin-1")))
    if environ.get("CONTENT_TYPE"):
        headers.append((b"content-type", environ["CONTENT_TYPE"].encode("latin-1")))
    if length > 0:
        headers.append((b"content-length", str(length).encode("latin-1")))

    raw_path = environ.get("PATH_INFO", "/").encode("latin-1")
    scheme = environ.get("HTTP_X_FORWARDED_PROTO") or environ.get("wsgi.url_scheme", "http")
    scope = {
        "type": "http",
        "asgi": {"version": "3.0", "spec_version": "2.3"},
        "http_version": environ.get("SERVER_PROTOCOL", "HTTP/1.1").split("/")[-1],
        "method": environ["REQUEST_METHOD"],
        "scheme": scheme,
        "path": raw_path.decode("utf-8", "replace"),
        "raw_path": raw_path,
        "root_path": environ.get("SCRIPT_NAME", ""),
        "query_string": environ.get("QUERY_STRING", "").encode("latin-1"),
        "headers": headers,
        "client": (environ.get("REMOTE_ADDR", ""), int(environ.get("REMOTE_PORT") or 0)),
        "server": (environ.get("SERVER_NAME", ""), int(environ.get("SERVER_PORT") or 0)),
    }

    response = {"status": 500, "headers": []}
    chunks = []

    async def run():
        done = asyncio.Event()
        body_sent = False

        async def receive():
            nonlocal body_sent
            if not body_sent:
                body_sent = True
                return {"type": "http.request", "body": body, "more_body": False}
            await done.wait()
            return {"type": "http.disconnect"}

        async def send(message):
            if message["type"] == "http.response.start":
                response["status"] = message["status"]
                response["headers"] = message.get("headers", [])
            elif message["type"] == "http.response.body":
                chunks.append(message.get("body", b""))
                if not message.get("more_body", False):
                    done.set()

        await asgi_app(scope, receive, send)
        done.set()

    asyncio.run(run())

    start_response(
        _status_line(response["status"]),
        [(k.decode("latin-1"), v.decode("latin-1")) for k, v in response["headers"]],
    )
    return [b"".join(chunks)]
