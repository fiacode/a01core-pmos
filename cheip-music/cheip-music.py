#!/usr/bin/env python3
"""Cheip Music: reproductor de musica para el Samsung Galaxy A01 Core.

Funciona sobre postmarketOS (kernel 4.14 del A01 Core, sin GPU, con la
pantalla por DRM/modesetting). Decodifica a PCM con mpg123/flac/oggdec y
reproduce por ALSA con ossaudiodev, sin depender de GStreamer ni de mpv.

- Interfaz GTK3 a pantalla completa con lista de temas.
- Botones de hardware (volumen, siguiente, anterior, play/pausa) leidos de
  /dev/input/event* (hacen falta permisos: ver 99-chep-music.rules).
- Volumen del codec con amixer (busybox) para que los botones del telefono
  tambien suban y bajen el volumen de verdad.
"""

import os
import re
import struct
import subprocess
import sys
import threading
import time

import gi

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
from gi.repository import Gdk, GLib, Gtk  # noqa: E402

AUDIO_EXT = {
    ".mp3": ["mpg123", "--quiet", "--stdout"],
    ".flac": ["flac", "--decode", "--stdout"],
    ".ogg": ["oggdec", "--quiet", "--output=raw"],
    ".oga": ["oggdec", "--quiet", "--output=raw"],
    ".opus": ["opusdec", "--quiet", "--output=raw"],
    ".wav": ["cat"],
    ".m4a": ["m4adec"],
    ".aac": ["faad"],
}

DEFAULT_DIRS = [
    os.path.expanduser("~/Music"),
    os.path.expanduser("~/Musica"),
    os.path.expanduser("~/Downloads"),
]

# Codigos de tecla de Linux (input-event-codes.h)
KEYS = {
    114: "volumedown",
    115: "volumeup",
    163: "next",
    164: "playpause",
    165: "prev",
    166: "stop",
}


def log(msg):
    sys.stderr.write("cheip-music: %s\n" % msg)
    sys.stderr.flush()


def codec_volume(delta):
    """Sube o baja el volumen del codec (busybox amixer)."""
    try:
        out = subprocess.run(["amixer", "get", "Headphone"],
                             capture_output=True, text=True, timeout=3).stdout
        cur = int(re.search(r"\[(\d+)%\]", out).group(1))
    except Exception:
        return None
    new = max(0, min(100, cur + delta))
    try:
        subprocess.run(["amixer", "set", "Headphone", "%d%%" % new],
                       capture_output=True, timeout=3)
    except Exception:
        return None
    return new


class Decoder(threading.Thread):
    """Decodifica un archivo a PCM y lo escribe en el dispositivo ALSA."""

    def __init__(self, path, pcm):
        threading.Thread.__init__(self, daemon=True)
        self.path = path
        self.pcm = pcm
        self.proc = None
        self.stop_flag = False
        self.error = None

    def run(self):
        ext = os.path.splitext(self.path)[1].lower()
        cmd = AUDIO_EXT.get(ext)
        if cmd is None:
            self.error = "formato no soportado: %s" % ext
            return
        cmd = list(cmd) + [self.path]
        try:
            self.proc = subprocess.Popen(cmd, stdout=subprocess.PIPE,
                                         stderr=subprocess.DEVNULL)
        except Exception as exc:
            self.error = str(exc)
            return
        try:
            while not self.stop_flag:
                chunk = self.proc.stdout.read(8192)
                if not chunk:
                    break
                self.pcm.write(chunk)
        except Exception as exc:
            self.error = str(exc)
        finally:
            try:
                self.pcm.close()
            except Exception:
                pass

    def stop(self):
        self.stop_flag = True
        if self.proc and self.proc.poll() is None:
            try:
                self.proc.terminate()
            except Exception:
                pass


class KeyReader(threading.Thread):
    """Lee los botones del telefono por evdev."""

    def __init__(self, callback):
        threading.Thread.__init__(self, daemon=True)
        self.callback = callback
        self.fds = []

    def open_devices(self):
        try:
            names = sorted(os.listdir("/dev/input"))
        except OSError:
            return
        for name in names:
            if not name.startswith("event"):
                continue
            path = "/dev/input/" + name
            try:
                fd = os.open(path, os.O_RDONLY)
            except OSError:
                continue
            try:
                os.fcntl(fd, 1032, 1)  # F_SETFL O_NONBLOCK
            except Exception:
                pass
            self.fds.append(fd)

    def run(self):
        self.open_devices()
        if not self.fds:
            log("sin acceso a /dev/input (faltan permisos: udev rule)")
            return
        fmt = "llHHi"
        size = struct.calcsize(fmt)
        while True:
            for fd in self.fds:
                try:
                    data = os.read(fd, size * 8)
                except OSError:
                    continue
                if not data:
                    continue
                for off in range(0, len(data) - size + 1, size):
                    _sec, _usec, etype, code, value = struct.unpack(fmt, data[off:off + size])
                    if etype != 0x01 or value != 1:
                        continue
                    name = KEYS.get(code)
                    if name:
                        self.callback(name)


class CheipMusic(Gtk.ApplicationWindow):
    def __init__(self):
        Gtk.ApplicationWindow.__init__(self, application=None,
                                       title="Cheip Music")
        self.set_default_size(720, 1480)
        self.fullscreen()
        self.decoder = None
        self.pcm = None
        self.playlist = []
        self.index = -1
        self.started = 0.0
        self.pos = 0.0
        self.volume = codec_volume(0) or 50

        # --- interfaz ---
        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        root.set_border_width(10)
        self.add(root)

        header = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        self.title = Gtk.Label(label="Cheip Music", xalign=0)
        self.title.set_ellipsize(3)  # PANGO_ELLIPSIZE_END
        self.title.set_selectable(True)
        header.pack_start(self.title, True, True, 0)
        btn_open = Gtk.Button(label="Carpeta")
        btn_open.connect("clicked", self.on_open_folder)
        header.pack_start(btn_open, False, False, 0)
        root.pack_start(header, False, False, 0)

        self.info = Gtk.Label(label="Sin reproducción", xalign=0)
        self.info.set_ellipsize(3)
        root.pack_start(self.info, False, False, 0)

        self.progress = Gtk.ProgressBar()
        self.progress.set_show_text(True)
        root.pack_start(self.progress, False, False, 0)

        controls = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        controls.set_halign(Gtk.Align.CENTER)
        for label, cb in (("Anterior", self.on_prev), ("Play", self.on_play),
                          ("Pausa", self.on_pause), ("Siguiente", self.on_next),
                          ("Parar", self.on_stop)):
            b = Gtk.Button(label=label)
            b.connect("clicked", cb)
            controls.pack_start(b, False, False, 0)
        root.pack_start(controls, False, False, 0)

        self.store = Gtk.ListStore(str, str)
        self.view = Gtk.TreeView(model=self.store)
        self.view.set_headers_visible(False)
        self.view.append_column(Gtk.TreeViewColumn("t", Gtk.CellRendererText(), text=0))
        self.view.append_column(Gtk.TreeViewColumn("a", Gtk.CellRendererText(), text=1))
        self.view.get_column(1).set_visible(False)
        self.view.connect("row-activated", self.on_row_activated)
        scroll = Gtk.ScrolledWindow()
        scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        scroll.add(self.view)
        root.pack_start(scroll, True, True, 0)

        self.status = Gtk.Label(label="", xalign=0)
        root.pack_start(self.status, False, False, 0)

        self.load_dir(os.path.expanduser("~/Music"))
        GLib.timeout_add(250, self.tick)
        KeyReader(self.on_key).start()
        self.connect("destroy", Gtk.main_quit)

    # --- lista ---
    def load_dir(self, path):
        self.store.clear()
        self.playlist = []
        if not path or not os.path.isdir(path):
            self.status.set_text("carpeta no encontrada: %s" % path)
            return
        for root, _dirs, files in os.walk(path):
            for name in sorted(files):
                if os.path.splitext(name)[1].lower() in AUDIO_EXT:
                    full = os.path.join(root, name)
                    self.playlist.append(full)
                    self.store.append([name, full])
        self.status.set_text("%d temas en %s" % (len(self.playlist), path))

    def on_open_folder(self, _btn):
        chooser = Gtk.FileChooserDialog(
            title="Elegir carpeta de música", parent=self,
            action=Gtk.FileChooserAction.SELECT_FOLDER)
        chooser.add_buttons("Cancelar", Gtk.ResponseType.CANCEL,
                            "Abrir", Gtk.ResponseType.OK)
        if chooser.run() == Gtk.ResponseType.OK:
            self.load_dir(chooser.get_filename())
        chooser.destroy()

    # --- reproduccion ---
    def on_row_activated(self, _view, path, _col):
        idx = path.get_indices()[0]
        self.play_index(idx)

    def play_index(self, idx):
        if not (0 <= idx < len(self.playlist)):
            return
        self.stop_current()
        self.index = idx
        path = self.playlist[idx]
        try:
            import ossaudiodev
            self.pcm = ossaudiodev.open("hw:0,0")
        except Exception as exc:
            self.status.set_text("no se pudo abrir ALSA: %s" % exc)
            log("ALSA: %s" % exc)
            return
        self.decoder = Decoder(path, self.pcm)
        self.decoder.start()
        self.started = time.time()
        self.pos = 0.0
        self.title.set_text(os.path.basename(path))
        self.info.set_text(path)

    def stop_current(self):
        if self.decoder:
            self.decoder.stop()
            self.decoder = None
        self.pcm = None

    def on_play(self, _b):
        if self.index >= 0 and not self.decoder:
            self.play_index(self.index)

    def on_pause(self, _b):
        if self.pcm and self.decoder and self.decoder.proc:
            try:
                self.decoder.proc.send_signal(19)  # SIGSTOP
                self.status.set_text("en pausa")
            except Exception:
                pass

    def on_stop(self, _b):
        self.stop_current()
        self.index = -1
        self.title.set_text("Cheip Music")
        self.info.set_text("Sin reproducción")
        self.progress.set_value(0)

    def on_next(self, _b):
        if self.playlist:
            self.play_index((self.index + 1) % len(self.playlist))

    def on_prev(self, _b):
        if self.playlist:
            self.play_index((self.index - 1) % len(self.playlist))

    # --- teclado del telefono ---
    def on_key(self, name):
        if name == "next":
            self.on_next(None)
        elif name == "prev":
            self.on_prev(None)
        elif name == "playpause":
            if self.decoder:
                self.on_stop(None)
            else:
                self.on_play(None)
        elif name == "stop":
            self.on_stop(None)
        elif name in ("volumeup", "volumedown"):
            delta = 5 if name == "volumeup" else -5
            vol = codec_volume(delta)
            if vol is not None:
                self.volume = vol
                self.status.set_text("volumen %d%%" % vol)

    # --- refresco ---
    def tick(self):
        if self.decoder:
            if self.decoder.error:
                self.status.set_text("error: %s" % self.decoder.error)
            elif self.decoder.proc and self.decoder.proc.poll() is not None:
                self.status.set_text("terminado")
                self.decoder = None
            else:
                self.pos = time.time() - self.started
                self.progress.set_fraction(min(1.0, (self.pos % 1) if False else 0.0))
                self.progress.set_text("%.0f s" % self.pos)
        return True


def main():
    # La pantalla no debe apagarse mientras suena.
    try:
        subprocess.run(["xset", "-dpms", "s", "off"], capture_output=True)
    except Exception:
        pass
    app = CheipMusic()
    app.show_all()
    Gtk.main()


if __name__ == "__main__":
    main()
