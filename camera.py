"""Previsualización NV12 para Qt Quick y guardado de fotos sin detener la cámara."""
import sys
import queue
import subprocess
import tempfile
import threading
import time
from datetime import datetime
from pathlib import Path

from PyQt6.QtCore import QObject, QSize, QUrl, QTimer, QStandardPaths, pyqtSignal, pyqtSlot
from PyQt6.QtGui import QImage, QTransform
from PyQt6.QtMultimedia import QVideoFrame, QVideoFrameFormat

from threads import enqueue
from library import pictures_dir, location


def sources():
    if any(Path("/dev").glob("media*")):
        yield "libcamerasrc ! video/x-raw,format=NV12,width=1280,height=720,interlace-mode=progressive"
    for node in sorted(Path("/dev").glob("video[0-9]*")):
        name = Path("/sys/class/video4linux", node.name, "name")
        try:
            if any(word in name.read_text().lower() for word in ("codec", "isp", "decoder")):
                continue
        except OSError:
            pass
        yield f"v4l2src device={node} ! video/x-raw,width=[320,1280],height=[240,960] ! videoconvert ! video/x-raw,format=NV12"
        yield f"v4l2src device={node} ! image/jpeg,width=[320,1280],height=[240,960] ! jpegdec ! videoconvert ! video/x-raw,format=NV12"


def copy_frame(sample, GstVideo):
    # One copy per plane. Qt's video shader converts NV12 directly on the GPU.
    info = GstVideo.VideoInfo.new_from_caps(sample.get_caps())
    format_ = QVideoFrameFormat(QSize(info.width, info.height), QVideoFrameFormat.PixelFormat.Format_NV12)
    frame = QVideoFrame(format_)
    if not frame.map(QVideoFrame.MapMode.WriteOnly):
        raise RuntimeError("Video buffer unavailable")
    try:
        buffer = sample.get_buffer()
        for plane, rows in enumerate((info.height, (info.height + 1) // 2)):
            stride = info.stride[plane]
            pitch = frame.bytesPerLine(plane)
            data = buffer.extract_dup(info.offset[plane], stride * rows)
            dest = frame.bits(plane)
            dest.setsize(frame.mappedBytes(plane))
            if stride == pitch:
                dest[:len(data)] = data
            else:
                for row in range(rows):
                    dest[row * pitch:row * pitch + info.width] = data[row * stride:row * stride + info.width]
    finally:
        frame.unmap()
    return frame


def framed(image, zoom, aspect, turns):
    """Use the same centered region as the viewfinder. Keep even dimensions for H.264."""
    if image.isNull():
        return image
    width, height = image.width(), image.height()
    if aspect > 0:
        width, height = min(width, height * aspect), min(height, width / aspect)
    width, height = (max(2, int(n / zoom) & ~1) for n in (width, height))
    if width != image.width() or height != image.height():
        image = image.copy((image.width() - width) // 2, (image.height() - height) // 2, width, height)
    return image.transformed(QTransform().rotate(turns * 90)) if turns else image


class CameraStream(QObject):
    state = pyqtSignal(str)
    inputCount = pyqtSignal(int)
    captured = pyqtSignal(str)
    movieSaved = pyqtSignal(str)
    _finished = pyqtSignal(object, str)
    failed = pyqtSignal(str)
    _frame = pyqtSignal(object, QVideoFrame)
    _unavailable = pyqtSignal(object)

    def __init__(self):
        super().__init__()
        self.framing = (1, 0, 0)
        self.device_index = 0
        self.isolated = False
        self.access = lambda key: True
        self.owner = ""
        self.sink = None
        self.session = None
        self.stop_event = None
        self._device_lock = threading.Lock()
        self._frame.connect(self._show)
        self._unavailable.connect(self._report)
        self._video = None
        self._timer = QTimer(self)
        self._timer.setInterval(40)
        self._timer.timeout.connect(self._sample)
        self._finished.connect(self._finalized)

    @pyqtSlot(float, float, int)
    def frameSettings(self, zoom, aspect, turns):
        self.framing = (max(1, min(6, zoom)), max(0, min(10, aspect)), turns % 4)

    @pyqtSlot(str, bool)
    def accessChanged(self, key, enabled):
        if not enabled and self.owner == key:
            self.stop()
            self.state.emit("Acceso a la cámara desactivado")

    @pyqtSlot()
    def nextInput(self):
        if self.owner == "camera" and self.sink is not None and not self._video:
            self.device_index += 1
            self.start(self.sink, self.owner)

    @pyqtSlot(QObject, str)
    def start(self, sink, owner):
        self.stop()
        if owner not in ("camera", "scan") or not self.access(owner):
            self.state.emit("Activá la cámara en Ajustes → Permisos")
            return
        self.owner = owner
        self.sink = sink
        self.sink.setVideoFrame(QVideoFrame())
        self.stop_event = threading.Event()
        self.state.emit("Abriendo cámara…")
        if self.isolated:
            self._report(self.stop_event)
            return
        if sys.platform.startswith("linux"):
            enqueue(self._stream, self.stop_event, self.device_index, pool="capture")
        else:  # La cámara solo se usa en Linux (libcamera / V4L2)
            self._report(self.stop_event)

    @pyqtSlot()
    def stop(self):
        self.finishClip()
        if self.stop_event:
            self.stop_event.set()
            self.stop_event = None
        if self.session:
            self.session.camera().stop()
            self.session.setVideoSink(None)
            self.session.deleteLater()
            self.session = None
        self.sink = None
        self.owner = ""

    @pyqtSlot(QObject)
    def release(self, sink):
        if self.sink is sink:
            self.stop()

    @pyqtSlot(result=bool)
    def startClip(self):
        if self._video or not self.sink or not self.sink.videoFrame().isValid():
            return False
        self._video = (queue.Queue(maxsize=2), threading.Event())
        self._sample()
        self._timer.start()
        enqueue(self._record_clip, self._video, self.framing, pool="capture")
        return True

    def _sample(self):
        if self._video and self.sink and not self._video[0].full():
            frame = self.sink.videoFrame()
            if frame.isValid():
                self._video[0].put_nowait((time.monotonic(), frame))

    @pyqtSlot()
    def finishClip(self):
        self._timer.stop()
        if self._video:
            self._video[1].set()

    @pyqtSlot(object, str)
    def _finalized(self, token, url):
        if self._video is token:
            self._timer.stop()
            self._video = None
            if url:
                self.movieSaved.emit(url)
            else:
                self.failed.emit("No se pudo grabar el vídeo.")

    def _record_clip(self, session, framing):
        # Keep just two source frames. Expensive conversion, encoding and I/O
        # all run off the GUI thread even if the camera outpaces the encoder.
        frames, stop = session
        output = ""
        process = None
        try:
            folder = location(QStandardPaths.StandardLocation.MoviesLocation) / "BeyondOS"
            folder.mkdir(exist_ok=True, parents=True)
            destination = folder / datetime.now().strftime("Clip_%Y%m%d_%H%M%S_%f.mp4")
            with tempfile.TemporaryDirectory(dir=folder) as tmp:
                path = Path(tmp) / "clip.mp4"
                count = 0
                while not stop.is_set() or not frames.empty():
                    try:
                        timestamp, frame = frames.get(timeout=0.2)
                    except queue.Empty:
                        continue
                    image = framed(frame.toImage(), *framing).convertToFormat(QImage.Format.Format_RGBA8888)
                    if image.isNull():
                        continue
                    if not process:
                        size = image.size()
                        start = timestamp
                        process = subprocess.Popen([
                            "ffmpeg", "-nostdin", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgba",
                            "-s", f"{size.width()}x{size.height()}", "-r", "25", "-i", "pipe:0",
                            "-an", "-c:v", "libx264", "-preset", "ultrafast", "-threads", "2",
                            "-crf", "22", "-pix_fmt", "yuv420p", "-movflags", "+faststart", str(path)],
                            stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                    if image.size() != size:
                        break
                    data = image.constBits().asstring(image.sizeInBytes())
                    elapsed = timestamp - start
                    for _ in range(max(0, min(5, 1 + round(elapsed * 25) - count))):
                        process.stdin.write(data)
                        count += 1
                    if elapsed >= 180 or path.exists() and path.stat().st_size > 60*1024*1024:
                        break
                if process:
                    process.stdin.close()
                    if process.wait(timeout=12) == 0 and count:
                        path.replace(destination)
                        output = QUrl.fromLocalFile(str(destination)).toString()
        except (OSError, subprocess.SubprocessError, RuntimeError):
            pass
        finally:
            if process and process.poll() is None:
                process.kill()
                process.wait()
            self._finished.emit(session, output)

    def _stream(self, stopped, index):
        try:
            self._stream_inner(stopped, index)
        except Exception:
            self._unavailable.emit(stopped)
            raise

    def _stream_inner(self, stopped, index):
        # Keep raw and JPEG alternatives for a single V4L2 node together.
        paths = {}
        for pipeline in sources():
            paths.setdefault(pipeline.split(" ! ", 1)[0], []).append(pipeline)
        if stopped.is_set():
            return
        self.inputCount.emit(len(paths))
        groups = list(paths.values())
        start = index % max(1, len(groups))
        devices = [s for group in groups[start:] + groups[:start] for s in group]
        if devices:
            import gi
            gi.require_version("Gst", "1.0")
            gi.require_version("GstVideo", "1.0")
            from gi.repository import GLib, Gst, GstVideo
            Gst.init(None)
            # A new preview can start while the previous pipeline is releasing the sensor.
            with self._device_lock:
                for device in devices:
                    if stopped.is_set():
                        return
                    pipeline = None
                    try:
                        pipeline = Gst.parse_launch(device + " ! appsink name=frames max-buffers=1 drop=true sync=false")
                        frames = pipeline.get_by_name("frames")
                        pipeline.set_state(Gst.State.PLAYING)
                        bus = pipeline.get_bus()
                        deadline = time.monotonic() + 4
                        pending = threading.Event()
                        while not stopped.is_set() and time.monotonic() < deadline:
                            if bus.pop_filtered(Gst.MessageType.ERROR | Gst.MessageType.EOS):
                                break
                            sample = frames.emit("try-pull-sample", 150 * Gst.MSECOND)
                            if sample is None:
                                continue
                            deadline = time.monotonic() + 3
                            if pending.is_set():
                                continue
                            frame = copy_frame(sample, GstVideo)
                            pending.set()
                            self._frame.emit((stopped, pending), frame)
                    except (GLib.Error, RuntimeError, ValueError, TypeError) as exc:
                        print("Cámara:", exc, file=sys.stderr)
                    finally:
                        if pipeline:
                            pipeline.set_state(Gst.State.NULL)
        if not stopped.is_set():
            self._unavailable.emit(stopped)

    @pyqtSlot(object, QVideoFrame)
    def _show(self, token, frame):
        stopped, pending = token
        if self.stop_event is stopped and self.sink:
            if not self.sink.videoFrame().isValid():
                self.state.emit("")
            self.sink.setVideoFrame(frame)
        pending.clear()

    @pyqtSlot(object)
    def _report(self, stopped):
        if self.stop_event is stopped:
            self.state.emit("Cámara no disponible")

    @pyqtSlot()
    def capture(self):
        frame = self.sink.videoFrame() if self.sink else QVideoFrame()
        if not frame.isValid():
            self.failed.emit("Espera a que la cámara esté lista.")
            return

        framing = self.framing

        def save():
            try:
                folder = pictures_dir()
                folder.mkdir(parents=True, exist_ok=True)
                path = folder / datetime.now().strftime("BeyondOS_%Y%m%d_%H%M%S_%f.jpg")
                if framed(frame.toImage(), *framing).save(str(path), "JPEG", 94):
                    self.captured.emit(QUrl.fromLocalFile(str(path)).toString())
                    return
            except OSError:
                pass
            self.failed.emit("No se pudo guardar la foto.")

        enqueue(save)
