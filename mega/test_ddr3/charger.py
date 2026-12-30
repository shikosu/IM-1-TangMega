#!/usr/bin/env python3
"""Charge le test DDR3 en SRAM (jamais en flash), puis lit le port série et garde une copie du texte.

Usage : python3 charger.py [durée en secondes, 90 par défaut] [--lire]     (--lire : ne recharge pas la puce)
"""
import glob, os, pathlib, select, subprocess, sys, termios, threading, time
ICI = pathlib.Path(__file__).resolve().parent
FS = ICI / "build/syn/impl/pnr/ddt.fs"
args = [a for a in sys.argv[1:] if a != "--lire"]
duree = float(args[0]) if args else 90.0

def port():
    p = sorted(glob.glob("/dev/cu.usbserial*"))           # le débogueur expose JTAG (…0) et UART (…1) : on veut le dernier
    return p[-1] if p else None
if not port(): sys.exit("Carte non vue : est-elle allumée (bouton PWR), câble sur USB-DEBUG ?")

def ouvre():
    fd = os.open(port(), os.O_RDWR | os.O_NOCTTY | os.O_NONBLOCK)
    a = termios.tcgetattr(fd)
    a[0] = a[1] = a[3] = 0; a[2] = termios.CS8 | termios.CREAD | termios.CLOCAL; a[4] = a[5] = termios.B115200
    termios.tcsetattr(fd, termios.TCSANOW, a); termios.tcflush(fd, termios.TCIOFLUSH)
    return fd
recu, stop = bytearray(), threading.Event()
vu = threading.Event()
if "--lire" in sys.argv: vu.set()
def lit():
    fd = None
    while not stop.is_set():
        try:
            if fd is None: fd = ouvre()
            if select.select([fd], [], [], 0.2)[0]:
                d = os.read(fd, 4096)
                if not d: raise OSError("port fermé")
                recu.extend(d)
                if not vu.is_set():                       # le débogueur garde l'ancien texte : attendre notre titre
                    k = max(recu.rfind(b"=== IM-1"), recu.rfind(b"DDR3 : calib"))
                    if k < 0: continue
                    d = bytes(recu[k:]); del recu[:k]; vu.set()
                sys.stdout.write(d.decode("latin-1").replace("\r", "")); sys.stdout.flush()
        except (OSError, TypeError):
            if fd is not None: os.close(fd)
            fd = None; time.sleep(0.3)
th = threading.Thread(target=lit); th.start()
code = 0
try:
    if "--lire" not in sys.argv:
        r = subprocess.run(["openFPGALoader", "-b", "tangmega138k", str(FS)], capture_output=True, text=True)   # pas de -f
        code = r.returncode
        if code: print(r.stdout[-800:], r.stderr[-800:])
    if code == 0: time.sleep(duree)
except KeyboardInterrupt: pass
stop.set(); th.join()
j = ICI / "build" / time.strftime("mesure_%Y%m%d_%H%M%S.txt")
j.parent.mkdir(exist_ok=True); j.write_bytes(bytes(recu)); print(f"\n[{len(recu)} octets reçus, copie dans {j}]")
sys.exit(code)
