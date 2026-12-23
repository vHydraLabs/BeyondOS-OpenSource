"""Genera assets/cursor/atlas.png: 22 cursores de 32 px en el orden de Qt::CursorShape, 8 por fila."""
from pathlib import Path

from PyQt6.QtCore import QPointF, QRectF, Qt
from PyQt6.QtGui import QColor, QGuiApplication, QImage, QPainter, QPainterPath, QPen

app = QGuiApplication([])
atlas = QImage(8 * 32, 3 * 32, QImage.Format.Format_ARGB32_Premultiplied)
atlas.fill(0)
p = QPainter(atlas)
p.setRenderHint(QPainter.RenderHint.Antialiasing)


def pen(color, width):
    return QPen(QColor(color), width, Qt.PenStyle.SolidLine, Qt.PenCapStyle.RoundCap, Qt.PenJoinStyle.RoundJoin)


def shape(path, fill=True):
    """Negro con un filo claro para que se vea sobre fondos oscuros."""
    brush = QColor("#000000") if fill else Qt.BrushStyle.NoBrush
    p.setBrush(Qt.BrushStyle.NoBrush)
    p.setPen(pen("#f2ffffff", 5 if fill else 6))
    p.drawPath(path)
    p.setBrush(brush)
    p.setPen(pen("#000000", 2.6 if fill else 3))
    p.drawPath(path)


def poly(*points, close=True):
    path = QPainterPath(QPointF(*points[0]))
    for point in points[1:]:
        path.lineTo(QPointF(*point))
    if close:
        path.closeSubpath()
    return path


def arrow():
    shape(poly((4, 3), (27, 13), (16.5, 17.5), (12.5, 28)))


def lines(*segments):
    path = QPainterPath()
    for segment in segments:
        path.addPath(poly(*segment, close=False))
    shape(path, False)


def circle(x, y, r, fill=False):
    path = QPainterPath()
    path.addEllipse(QPointF(x, y), r, r)
    shape(path, fill)


def double(angle):
    p.translate(16, 16)
    p.rotate(angle)
    lines([(-10, 0), (10, 0)], [(-6, -5), (-11, 0), (-6, 5)], [(6, -5), (11, 0), (6, 5)])


def hand(fingers):
    path = QPainterPath()
    path.addRoundedRect(QRectF(9, 14, 16, 14), 6, 6)
    for x, top in fingers:
        finger = QPainterPath()
        finger.addRoundedRect(QRectF(x, top, 4.4, 20 - top), 2.2, 2.2)
        path = path.united(finger)
    shape(path)


def badge(draw):
    arrow()
    circle(23, 24, 6, True)
    p.setPen(pen("#ffffff", 1.8))
    draw()


shapes = [
    arrow,
    lambda: lines([(16, 28), (16, 5)], [(10, 11), (16, 4), (22, 11)]),
    lambda: lines([(16, 5), (16, 27)], [(5, 16), (27, 16)]),
    lambda: (circle(16, 16, 9), circle(16, 7, 2.5, True)),
    lambda: lines([(16, 7), (16, 25)], [(12, 5), (16, 7), (20, 5)], [(12, 27), (16, 25), (20, 27)]),
    lambda: double(90), lambda: double(0), lambda: double(-45), lambda: double(45),
    lambda: lines([(16, 5), (16, 27)], [(5, 16), (27, 16)], [(12, 9), (16, 5), (20, 9)], [(12, 23), (16, 27), (20, 23)],
                  [(9, 12), (5, 16), (9, 20)], [(23, 12), (27, 16), (23, 20)]),
    lambda: None,
    lambda: lines([(6, 13), (26, 13)], [(6, 19), (26, 19)], [(16, 12), (16, 5)], [(16, 20), (16, 27)]),
    lambda: lines([(13, 6), (13, 26)], [(19, 6), (19, 26)], [(12, 16), (5, 16)], [(20, 16), (27, 16)]),
    lambda: hand([(9.8, 3), (14.2, 12), (18, 13), (21, 14)]),
    lambda: (circle(16, 16, 10), lines([(9, 9), (23, 23)])),
    lambda: badge(lambda: p.drawText(QRectF(17, 18, 12, 12), Qt.AlignmentFlag.AlignCenter, "?")),
    lambda: (arrow(), circle(23, 24, 5)),
    lambda: hand([(9, 8), (13.5, 6), (18, 7), (21.5, 10)]),
    lambda: hand([(9, 13), (13.5, 12), (18, 12), (21.5, 13)]),
    lambda: badge(lambda: (p.drawLine(20, 24, 26, 24), p.drawLine(23, 21, 23, 27))),
    lambda: badge(lambda: p.drawLine(20, 24, 26, 24)),
    lambda: badge(lambda: (p.drawLine(20, 27, 26, 21), p.drawLine(22, 21, 26, 21))),
]
for index, draw in enumerate(shapes):
    p.save()
    p.translate(index % 8 * 32, index // 8 * 32)
    draw()
    p.restore()
p.end()
atlas.save(str(Path(__file__).resolve().parents[1] / "assets/cursor/atlas.png"))
