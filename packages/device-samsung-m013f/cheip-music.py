#!/usr/bin/env python3
"""Cheip Music: convierte el Samsung Galaxy A01 Core en un reproductor de musica.

Corre sobre postmarketOS (kernel 4.14 del A01 Core, pantalla por DRM/modesetting,
codec MT6357). Decodifica a PCM con mpg123/flac/oggdec y reproduce por ALSA con
ossaudiodev, sin GStreamer ni mpv.

Diseno: replica el aparato de referencia -> reloj y bateria arriba, icono
grande de la pista al centro y barra de botones abajo. Botones del telefono
(volumen, siguiente, anterior, play/pausa) leidos de /dev/input/event*.
"""

import os
import re
import subprocess
import sys
import threading
import time

import gi

gi.require_version("Gtk", "3.0")
from gi.repository import GLib, Gtk  # noqa: E402

AUDIO_EXT = {
    # mpg123/flac/oggdec se fuerzan a 44100 Hz, 2 canales, S16 little endian
    # para que el PCM sea siempre el mismo y se pueda volcar a paplay.
    ".mp3": ["mpg123", "--quiet", "--stdout", "--rate", "44100", "--stereo"],
    ".flac": ["flac", "--decode", "--stdout", "--force-raw-format",
              "--endian=little", "--sign=signed", "--channels=2",
              "--bps=16", "--sample-rate=44100"],
    ".ogg": ["oggdec", "--quiet", "--output=raw", "--rate=44100",
             "--channels=2", "--endian=little", "--sign=signed"],
    ".oga": ["oggdec", "--quiet", "--output=raw", "--rate=44100",
             "--channels=2", "--endian=little", "--sign=signed"],
    ".wav": ["aplay", "-D", "hw:0,0"],
}

# Reproductor de PCM crudo por ALSA (paplay = "aplay" leyendo de stdin).
# OJO: el "paplay" de alsa-utils es el de PULSEAUDIO, no el de ALSA.
# Para meter PCM crudo por ALSA se usa aplay con "-" (stdin).
PCM_PLAYER = ["aplay", "-D", "hw:0,0", "-f", "S16_LE", "-r", "44100",
               "-c", "2", "-"]

DEFAULT_DIRS = [
    os.path.expanduser("~/Music"),
    os.path.expanduser("~/Musica"),
    os.path.expanduser("~/Downloads"),
]

KEYS = {114: "volumedown", 115: "volumeup", 163: "next",
        164: "playpause", 165: "prev", 166: "stop"}


def log(msg):
    sys.stderr.write("cheip-music: %s\n" % msg)
    sys.stderr.flush()


def battery():
    """(porcentaje, cargando) leyendo sysfs."""
    base = "/sys/class/power_supply"
    try:
        for name in os.listdir(base):
            cap = os.path.join(base, name, "capacity")
            if os.path.exists(cap):
                with open(cap) as fh:
                    pct = int(fh.read().strip())
                status = os.path.join(base, name, "status")
                charging = False
                if os.path.exists(status):
                    with open(status) as fh:
                        charging = "Charging" in fh.read()
                return pct, charging
    except Exception:
        pass
    return None, False


def codec_volume(delta):
    """Sube o baja el volumen del codec (amixer de busybox)."""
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
    """Decodifica un archivo y lo reproduce por ALSA.

    Para MP3/FLAC/Ogg se encadena el decodificador con paplay (que reproduce
    el PCM por stdin). Para WAV se usa aplay directamente (el ya entiende la
    cabecera).
    """

    def __init__(self, path):
        threading.Thread.__init__(self, daemon=True)
        self.path = path
        self.proc = None
        self.player = None
        self.stop_flag = False
        self.error = None

    def run(self):
        ext = os.path.splitext(self.path)[1].lower()
        cmd = AUDIO_EXT.get(ext)
        if cmd is None:
            self.error = "formato no soportado: %s" % ext
            return
        try:
            if ext == ".wav":
                self.proc = subprocess.Popen(cmd + [self.path],
                                             stdout=subprocess.DEVNULL,
                                             stderr=subprocess.DEVNULL)
            else:
                self.player = subprocess.Popen(PCM_PLAYER,
                                              stdin=subprocess.PIPE,
                                              stdout=subprocess.DEVNULL,
                                              stderr=subprocess.DEVNULL)
                self.proc = subprocess.Popen(list(cmd) + [self.path],
                                             stdout=self.player.stdin,
                                             stderr=subprocess.DEVNULL)
        except Exception as exc:
            self.error = str(exc)
            return
        try:
            self.proc.wait()
        except Exception as exc:
            self.error = str(exc)

    def stop(self):
        self.stop_flag = True
        for proc in (self.proc, self.player):
            if proc and proc.poll() is None:
                try:
                    proc.terminate()
                except Exception:
                    pass


class KeyReader(threading.Thread):
    """Lee los botones del telefono por evdev.

    OJO: solo se abre el keypad (el que reporta "mtk-kpd"). Si se abriesen
    todos los /dev/input/event* se robarian los eventos del tactil y la
    pantalla dejaria de responder al dedo.
    """

    def __init__(self, callback):
        threading.Thread.__init__(self, daemon=True)
        self.callback = callback
        self.fds = []

    def keypad_devices(self):
        """Devuelve los event* que corresponden al teclado de botones."""
        names = []
        try:
            with open("/proc/bus/input/devices") as fh:
                block = []
                for line in fh:
                    if line.startswith("N: Name="):
                        block = [line]
                    elif line.startswith("H: Handlers="):
                        block.append(line)
                        name = block[0].split("=", 1)[1].strip()
                        if "kpd" in name.lower() or "keypad" in name.lower():
                            for ev in block[1].split("=", 1)[1].split():
                                if ev.startswith("event"):
                                    names.append("/dev/input/" + ev)
        except OSError:
            pass
        return names

    def run(self):
        for path in self.keypad_devices():
            try:
                self.fds.append(os.open(path, os.O_RDONLY))
            except OSError:
                continue
        if not self.fds:
            log("sin acceso al keypad (faltan permisos: regla de udev)")
            return
        fmt = "llHHi"
        size = struct_size = 16
        while True:
            for fd in self.fds:
                try:
                    data = os.read(fd, size * 8)
                except OSError:
                    continue
                if not data:
                    continue
                for off in range(0, len(data) - size + 1, size):
                    _s, _u, etype, code, value = unpack_event(data[off:off + size])
                    if etype == 0x01 and value == 1:
                        name = KEYS.get(code)
                        if name:
                            self.callback(name)


def unpack_event(chunk):
    import struct
    return struct.unpack("llHHi", chunk)


class CheipMusic(Gtk.Window):
    def __init__(self):
        Gtk.Window.__init__(self, title="Cheip Music")
        self.set_default_size(720, 1480)
        self.fullscreen()
        self.decoder = None
        self.pcm = None
        self.playlist = []
        self.index = -1
        self.started = 0.0
        self.pos = 0.0
        self.volume = codec_volume(0) or 50
        self.show_list = False
        self.screen_off = False
        self.last_activity = time.time()

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
        root.set_name("cheip-root")
        self.add(root)

        # --- barra superior: reloj y bateria ---
        top = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        top.set_border_width(8)
        self.clock = Gtk.Label(label="--:--", xalign=0)
        self.clock.set_ellipsize(3)
        top.pack_start(self.clock, True, True, 0)
        self.battery_bar = Gtk.ProgressBar()
        self.battery_bar.set_show_text(True)
        self.battery_bar.set_valign(Gtk.Align.CENTER)
        self.battery_bar.set_size_request(90, -1)
        top.pack_end(self.battery_bar, False, False, 0)
        root.pack_start(top, False, False, 0)

        # --- centro: icono grande + titulo ---
        center = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        center.set_valign(Gtk.Align.CENTER)
        center.set_halign(Gtk.Align.CENTER)

        self.cover = Gtk.Image.new_from_icon_name("multimedia-player",
                                                  Gtk.IconSize.DIALOG)
        self.cover.set_pixel_size(150)
        center.pack_start(self.cover, False, False, 0)

        self.title = Gtk.Label(label="Cheip Music")
        self.title.set_ellipsize(3)
        center.pack_start(self.title, False, False, 0)
        self.subtitle = Gtk.Label(label="sin musica")
        self.subtitle.set_ellipsize(3)
        center.pack_start(self.subtitle, False, False, 0)
        root.pack_start(center, True, True, 0)

        # --- lista (oculta por defecto) ---
        self.store = Gtk.ListStore(str, str)
        self.view = Gtk.TreeView(model=self.store)
        self.view.set_headers_visible(False)
        self.view.append_column(Gtk.TreeViewColumn("t", Gtk.CellRendererText(), text=0))
        self.view.append_column(Gtk.TreeViewColumn("a", Gtk.CellRendererText(), text=1))
        self.view.get_column(1).set_visible(False)
        self.view.connect("row-activated", self.on_row_activated)
        self.scroll = Gtk.ScrolledWindow()
        self.scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        self.scroll.add(self.view)
        root.pack_start(self.scroll, True, True, 0)
        self.scroll.hide()

        # --- progreso ---
        self.progress = Gtk.ProgressBar()
        self.progress.set_show_text(True)
        root.pack_start(self.progress, False, False, 0)

        # --- barra inferior de botones ---
        bar = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        bar.set_border_width(6)
        bar.set_halign(Gtk.Align.CENTER)
        self.buttons = []
        for icon, tip, cb in (
                ("media-skip-previous", "Anterior", self.on_prev),
                ("media-playback-start", "Play", self.on_play),
                ("media-playback-pause", "Pausa", self.on_pause),
                ("media-skip-next", "Siguiente", self.on_next),
                ("view-list-symbolic", "Lista", self.on_toggle_list),
                ("folder", "Carpeta", self.on_open_folder)):
            b = Gtk.Button()
            img = Gtk.Image.new_from_icon_name(icon, Gtk.IconSize.BUTTON)
            img.set_pixel_size(36)
            b.set_relief(Gtk.ReliefStyle.NONE)
            b.add(img)
            b.set_tooltip_text(tip)
            b.connect("clicked", cb)
            bar.pack_start(b, True, True, 0)
            self.buttons.append(b)
        root.pack_start(bar, False, False, 0)

        self.status = Gtk.Label(label="", xalign=0)
        self.status.set_ellipsize(3)
        root.pack_start(self.status, False, False, 0)

        self.load_dir(DEFAULT_DIRS[0])
        GLib.timeout_add(500, self.tick)
        KeyReader(self.on_key).start()
        self.connect("button-press-event", self.on_touch)
        self.connect("destroy", Gtk.main_quit)

    # --- lista ---
    def load_dir(self, path):
        self.store.clear()
        self.playlist = []
        if path and os.path.isdir(path):
            for root, _dirs, files in os.walk(path):
                for name in sorted(files):
                    if os.path.splitext(name)[1].lower() in AUDIO_EXT:
                        full = os.path.join(root, name)
                        self.playlist.append(full)
                        self.store.append([name, full])
        self.status.set_text("%d temas" % len(self.playlist))
        if not self.playlist:
            self.subtitle.set_text("sin musica en %s" % (path or "?"))

    def on_open_folder(self, _btn):
        chooser = Gtk.FileChooserDialog(
            title="Elegir carpeta de musica", parent=self,
            action=Gtk.FileChooserAction.SELECT_FOLDER)
        chooser.add_buttons("Cancelar", Gtk.ResponseType.CANCEL,
                            "Abrir", Gtk.ResponseType.OK)
        if chooser.run() == Gtk.ResponseType.OK:
            self.load_dir(chooser.get_filename())
        chooser.destroy()

    def on_toggle_list(self, _btn):
        self.show_list = not self.show_list
        if self.show_list:
            self.scroll.show()
        else:
            self.scroll.hide()

    def on_row_activated(self, _view, path, _col):
        self.play_index(path.get_indices()[0])

    # --- reproduccion ---
    def play_index(self, idx):
        if not (0 <= idx < len(self.playlist)):
            return
        self.stop_current()
        self.index = idx
        path = self.playlist[idx]
        self.decoder = Decoder(path)
        self.decoder.start()
        self.started = time.time()
        self.pos = 0.0
        name = os.path.basename(path)
        self.title.set_text(os.path.splitext(name)[0])
        self.subtitle.set_text(name)
        self.status.set_text("reproduciendo")

    def stop_current(self):
        if self.decoder:
            self.decoder.stop()
            self.decoder = None

    def on_play(self, _b):
        if self.index >= 0 and not self.decoder:
            self.play_index(self.index)
        elif self.index < 0 and self.playlist:
            self.play_index(0)

    def on_pause(self, _b):
        if self.decoder and self.decoder.proc:
            try:
                self.decoder.proc.send_signal(19)  # SIGSTOP
                self.status.set_text("en pausa")
            except Exception:
                pass

    def on_stop(self, _b):
        self.stop_current()
        self.index = -1
        self.title.set_text("Cheip Music")
        self.subtitle.set_text("sin musica")
        self.progress.set_value(0)
        self.status.set_text("")

    def on_next(self, _b):
        if self.playlist:
            self.play_index((self.index + 1) % len(self.playlist))

    def on_prev(self, _b):
        if self.playlist:
            self.play_index((self.index - 1) % len(self.playlist))

    # --- botones del telefono ---
    def on_key(self, name):
        if self.wake():
            return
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
            vol = codec_volume(5 if name == "volumeup" else -5)
            if vol is not None:
                self.volume = vol
                self.status.set_text("volumen %d%%" % vol)

    # --- pantalla: se apaga sola cuando no suena y se despierta al tocar ---
    def wake(self):
        """Si la pantalla esta dormida, la despierta y devuelve True."""
        if not self.screen_off:
            return False
        self.screen_off = False
        self.last_activity = time.time()
        try:
            subprocess.run(["xset", "dpms", "force", "on"], capture_output=True)
        except Exception:
            pass
        self.status.set_text("")
        return True

    def on_touch(self, _widget, _event):
        self.wake()

    def idle_check(self):
        """Con el reproductor parado, la pantalla se apaga a los 30 s."""
        if self.decoder or self.screen_off:
            return
        if time.time() - self.last_activity > 30:
            self.screen_off = True
            try:
                subprocess.run(["xset", "dpms", "force", "off"], capture_output=True)
            except Exception:
                pass

    # --- refresco ---
    def tick(self):
        now = time.time()
        self.clock.set_text(time.strftime("%H:%M"))
        pct, charging = battery()
        if pct is not None:
            self.battery_bar.set_fraction(pct / 100.0)
            self.battery_bar.set_text("%d%%%s" % (pct, " +" if charging else ""))
        if self.decoder:
            self.last_activity = now
            if self.decoder.error:
                self.status.set_text("error: %s" % self.decoder.error)
                self.decoder = None
            elif self.decoder.proc and self.decoder.proc.poll() is not None:
                self.status.set_text("terminado")
                self.decoder = None
            else:
                self.pos = now - self.started
                self.progress.set_text("%.0f s" % self.pos)
        else:
            self.idle_check()
        return True


def main():
    try:
        subprocess.run(["xset", "-dpms", "s", "off"], capture_output=True)
    except Exception:
        pass
    # Tema oscuro (el de referencia tiene pantalla negra). Solo tres temas del
    # sistema tienen gtk-3.0: Default, Emacs (oscuro) y Greybird.
    try:
        Gtk.Settings.get_default().set_property("gtk-theme-name", "Emacs")
    except Exception:
        pass

    app = CheipMusic()
    app.show_all()
    app.scroll.hide()
    # "cheip-music /ruta/al.mp3" arranca reproduciendo ese archivo.
    if len(sys.argv) > 1 and os.path.isfile(sys.argv[1]):
        path = sys.argv[1]
        app.playlist = [path]
        app.store.append([os.path.basename(path), path])
        app.play_index(0)
    Gtk.main()


if __name__ == "__main__":
    main()
