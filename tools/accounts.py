#!/usr/bin/python3
"""Cuentas de BeyondOS. Corre como root, activado por socket: una petición JSON por conexión."""
import ctypes
import fcntl
import grp
import json
import os
import pwd
import re
import socket
import struct
import subprocess
import sys
import time
from pathlib import Path

USERS, ADMINS = "beyondos-users", "beyondos-admin"
NAME = re.compile(r"[a-z][a-z0-9_-]{0,30}\Z")
RUN = Path("/run/beyondos")
DROPIN = Path("/etc/systemd/system/beyondos.service.d/user.conf")
GROUPS = ("video", "input", "render", "netdev", "audio", "bluetooth", USERS)


def members(group):
    entry = grp.getgrnam(group)
    return set(entry.gr_mem) | {u.pw_name for u in pwd.getpwall() if u.pw_gid == entry.gr_gid}


def shadow(name):
    for line in Path("/etc/shadow").read_text().splitlines():
        fields = line.split(":")
        if fields[0] == name:
            return fields[1]
    return "!"


def has_password(name):
    return shadow(name)[:1] == "$"


def check(name, password):
    """Sin contraseña puesta solo vale la cadena vacía."""
    stored = shadow(name)
    if not has_password(name):
        return password == ""
    library = ctypes.CDLL("libcrypt.so.1")
    library.crypt.restype = ctypes.c_char_p
    # Un intento a la vez, y los fallidos esperan.
    with open("/run/beyondos-accounts.lock", "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        result = library.crypt(password.encode(), stored.encode())
        ok = result is not None and result.decode() == stored
        if not ok:
            time.sleep(2)
    return ok


def valid_password(password):
    if not 4 <= len(password) <= 128 or "\n" in password or "\r" in password:
        raise ValueError("La contraseña debe tener al menos 4 caracteres.")


def set_password(name, password):
    valid_password(password)
    subprocess.run(["chpasswd"], input=f"{name}:{password}\n", text=True, check=True)


def require_admin(caller, password):
    if caller not in members(ADMINS):
        raise ValueError("Solo un administrador puede hacerlo.")
    if not has_password(caller):
        raise ValueError("Primero poné una contraseña a tu cuenta.")
    if not check(caller, password):
        raise ValueError("Contraseña incorrecta.")


def listing():
    admins = members(ADMINS)
    return [{"name": name, "full": pwd.getpwnam(name).pw_gecos.split(",")[0] or name,
             "admin": name in admins, "password": has_password(name)} for name in sorted(members(USERS))]


def switch(name):
    """Reinicia la sesión de BeyondOS como otra persona, ya desbloqueada."""
    user = pwd.getpwnam(name)
    DROPIN.parent.mkdir(parents=True, exist_ok=True)
    DROPIN.write_text(f"[Service]\nUser={name}\n")
    subprocess.run(["systemctl", "daemon-reload"], check=True)
    RUN.mkdir(exist_ok=True)
    RUN.chmod(0o1777)
    token = RUN / f"unlock-{user.pw_uid}"
    token.unlink(missing_ok=True)
    token.touch()
    os.chown(token, user.pw_uid, user.pw_gid)


def handle(caller, request):
    op = request.get("op")
    name, password = str(request.get("name", "")), str(request.get("password", ""))
    own = str(request.get("own", ""))
    if op == "list":
        return {"me": caller, "users": listing()}
    if op == "password":
        if has_password(caller) and not check(caller, own):
            raise ValueError("Contraseña incorrecta.")
        set_password(caller, password)
        return {}
    if op == "create":
        require_admin(caller, own)
        if not NAME.match(name):
            raise ValueError("Usá minúsculas y números, empezando con una letra.")
        valid_password(password)
        try:
            pwd.getpwnam(name)
        except KeyError:
            pass
        else:
            raise ValueError("Ese nombre ya existe.")
        subprocess.run(["useradd", "-m", "-s", "/bin/bash", name], check=True)
        for group in GROUPS:
            subprocess.run(["gpasswd", "-a", name, group], capture_output=True)
        set_password(name, password)
        user = pwd.getpwnam(name)
        for folder in ("Documents", "Downloads", "Music", "Pictures", "Videos"):
            path = Path(user.pw_dir, folder)
            path.mkdir(exist_ok=True)
            os.chown(path, user.pw_uid, user.pw_gid)
        return {}
    if name not in members(USERS):
        raise ValueError("No existe esa cuenta.")
    if op == "login":
        if not check(name, password):
            raise ValueError("Contraseña incorrecta.")
        return {"switch": name != caller}
    if op == "delete":
        require_admin(caller, own)
        if name in (caller, "beyondos"):
            raise ValueError("Esa cuenta no se puede eliminar.")
        # La carpeta personal se conserva.
        subprocess.run(["userdel", name], check=True)
        return {}
    raise ValueError("Petición desconocida.")


def main():
    connection = socket.socket(fileno=os.dup(0))
    _, uid, _ = struct.unpack("3i", connection.getsockopt(socket.SOL_SOCKET, socket.SO_PEERCRED, 12))
    response, target = {"ok": False, "error": "No se pudo completar."}, None
    try:
        caller = pwd.getpwuid(uid).pw_name
        if caller not in members(USERS):
            raise ValueError("Sin permiso.")
        request = json.loads(connection.makefile("rb").readline(4096))
        response = {"ok": True, **handle(caller, request)}
        if response.get("switch"):
            target = request["name"]
            switch(target)
    except ValueError as error:
        response = {"ok": False, "error": str(error)}
    except Exception as error:
        # El detalle va al diario, sin contraseñas.
        print(type(error).__name__, file=sys.stderr)
        response, target = {"ok": False, "error": "No se pudo completar."}, None
    connection.sendall((json.dumps(response) + "\n").encode())
    connection.close()
    if target:
        subprocess.run(["systemctl", "restart", "--no-block", "beyondos"])


if __name__ == "__main__":
    main()
