#!/usr/bin/python3
"""Doble clic en un programa de Windows: la primera vez pregunta si anclarlo, y lo abre con Wine."""
import hashlib
import os
import re
import sys
from pathlib import Path

APPS = Path.home() / ".local/share/applications"
INSTALLER = re.compile(r"setup|install|instal", re.IGNORECASE)


def entry_path(program):
    return APPS / f"beyondos-win-{hashlib.sha256(str(program).encode()).hexdigest()[:12]}.desktop"


def entry(program, pin, start):
    quoted = str(program).replace("\\", "\\\\").replace('"', '\\"').replace("%", "%%")
    name = program.stem.replace("\n", " ")
    return ("[Desktop Entry]\nType=Application\n"
            f"Name={name}\nExec=beyondos-exe --run \"{quoted}\"\nIcon=wine\n"
            f"X-BeyondOS-Pin={'true' if pin else 'false'}\nX-BeyondOS-Start={'true' if start else 'false'}\n")


def run(program):
    os.chdir(program.parent)
    os.execvp("wine", ["wine", "start", "/unix", str(program)])


def ask(program):
    """Devuelve (anclar, inicio) o None si se cancela."""
    from PyQt6.QtWidgets import QApplication, QCheckBox, QDialog, QDialogButtonBox, QLabel, QVBoxLayout
    app = QApplication.instance() or QApplication(sys.argv[:1])
    app.setDesktopFileName("beyondos-exe")
    dialog = QDialog()
    dialog.setWindowTitle("Programa de Windows")
    dialog.setStyleSheet("QDialog{background:#1b1b1f} QLabel,QCheckBox{color:white;font-size:15px}"
                         "QPushButton{background:#39393c;color:white;border:0;border-radius:16px;padding:8px 20px}"
                         "QPushButton:default{background:#ffa257;color:#102432}")
    layout = QVBoxLayout(dialog)
    layout.setContentsMargins(28, 24, 28, 22)
    layout.setSpacing(14)
    title = QLabel(f"Abrir «{program.stem}»")
    title.setWordWrap(True)
    layout.addStretch()
    layout.addWidget(title)
    pin, start = QCheckBox("¿Anclar a la barra de tareas?"), QCheckBox("¿Añadir al menú Inicio?")
    layout.addWidget(pin)
    layout.addWidget(start)
    buttons = QDialogButtonBox()
    buttons.addButton("Abrir", QDialogButtonBox.ButtonRole.AcceptRole).setDefault(True)
    buttons.addButton("Cancelar", QDialogButtonBox.ButtonRole.RejectRole)
    buttons.accepted.connect(dialog.accept)
    buttons.rejected.connect(dialog.reject)
    layout.addWidget(buttons)
    layout.addStretch()
    return (pin.isChecked(), start.isChecked()) if dialog.exec() else None


def main(arguments):
    silent = arguments[:1] == ["--run"]
    if len(arguments) != (2 if silent else 1):
        sys.exit("Uso: beyondos-exe programa.exe")
    program = Path(arguments[-1]).resolve()
    if not program.is_file():
        sys.exit("No existe el programa")
    target = entry_path(program)
    # Los instaladores crean sus propios accesos; un .msi nunca se ancla.
    if not silent and program.suffix.lower() == ".exe" and not INSTALLER.search(program.stem) and not target.exists():
        choice = ask(program)
        if choice is None:
            return
        APPS.mkdir(parents=True, exist_ok=True)
        target.write_text(entry(program, *choice))
    run(program)


if __name__ == "__main__":
    main(sys.argv[1:])
