#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""pongo_term_windows.py — Windows 原生 pongoterm 替代（不依赖 WSL）

连接 PongoOS（USB 05ac:4141），提供交互式命令行：
  /send <file>    上传文件到 PongoOS（如 m1n1 boot blob）
  bootm           发送 PongoOS 命令（原样发送；可发任意 pongoOS 命令）
  /help           显示帮助
  /exit           退出

一次性用法（等价于 pongo_send_windows.py）：
  python pongo_term_windows.py --boot <blob> [command]   # 默认 command=bootm

依赖：libusb-1.0.dll（Palera1nWin 的 toolchain\\dist\\openra1n-win\\ 里有；
      可用环境变量 PONGO_LIBUSB_DLL 指定，或放到脚本同目录）。
设备：需要 PongoOS 处于可被 libusb 访问的驱动（libusbK / WinUSB）；
      如找不到 05AC:4141，用 Palera1nWin 的 zadig.exe 给它装 libusbK。
"""
import ctypes
import os
import sys
import threading
import time

_dll_candidates = [
    os.environ.get("PONGO_LIBUSB_DLL"),
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "libusb-1.0.dll"),
    r"D:\dsh\Palera1nWin\toolchain\dist\openra1n-win\libusb-1.0.dll",
    r"C:\Palera1nWin\toolchain\dist\openra1n-win\libusb-1.0.dll",
    r"C:\Palera1nWin\toolchain\openra1n-win\libusb-1.0.dll",
]
DLL = next((p for p in _dll_candidates if p and os.path.exists(p)), _dll_candidates[0])
if not DLL or not os.path.exists(DLL):
    raise SystemExit(
        "找不到 libusb-1.0.dll。\n"
        "请设置环境变量 PONGO_LIBUSB_DLL 指向 Palera1nWin 的 libusb-1.0.dll，\n"
        "或把它复制到本脚本同目录。\n候选：\n  " + "\n  ".join(str(p) for p in _dll_candidates if p)
    )

VID = 0x05AC
PID = 0x4141
EP_IN = 0x81
EP_OUT = 0x02

lib = ctypes.CDLL(DLL)
lib.libusb_init.argtypes = [ctypes.c_void_p]
lib.libusb_init.restype = ctypes.c_int
lib.libusb_exit.argtypes = [ctypes.c_void_p]
lib.libusb_open_device_with_vid_pid.argtypes = [ctypes.c_void_p, ctypes.c_uint16, ctypes.c_uint16]
lib.libusb_open_device_with_vid_pid.restype = ctypes.c_void_p
lib.libusb_set_configuration.argtypes = [ctypes.c_void_p, ctypes.c_int]
lib.libusb_set_configuration.restype = ctypes.c_int
lib.libusb_claim_interface.argtypes = [ctypes.c_void_p, ctypes.c_int]
lib.libusb_claim_interface.restype = ctypes.c_int
lib.libusb_release_interface.argtypes = [ctypes.c_void_p, ctypes.c_int]
lib.libusb_release_interface.restype = ctypes.c_int
lib.libusb_close.argtypes = [ctypes.c_void_p]
lib.libusb_control_transfer.argtypes = [
    ctypes.c_void_p, ctypes.c_uint8, ctypes.c_uint8, ctypes.c_uint16,
    ctypes.c_uint16, ctypes.c_void_p, ctypes.c_uint16, ctypes.c_uint,
]
lib.libusb_control_transfer.restype = ctypes.c_int
lib.libusb_bulk_transfer.argtypes = [
    ctypes.c_void_p, ctypes.c_ubyte, ctypes.c_void_p, ctypes.c_int,
    ctypes.POINTER(ctypes.c_int), ctypes.c_uint,
]
lib.libusb_bulk_transfer.restype = ctypes.c_int


def open_pongo(timeout=120):
    ctx = ctypes.c_void_p()
    if lib.libusb_init(ctypes.byref(ctx)) != 0:
        raise SystemExit("libusb_init failed")
    end = time.time() + timeout
    while time.time() < end:
        h = lib.libusb_open_device_with_vid_pid(ctx, VID, PID)
        if h:
            lib.libusb_set_configuration(h, 1)
            r = lib.libusb_claim_interface(h, 0)
            if r == 0:
                print("connected to PongoOS")
                return ctx, h
            lib.libusb_close(h)
        time.sleep(0.5)
    lib.libusb_exit(ctx)
    raise SystemExit(
        "PongoOS 05ac:4141 not found.\n"
        "  1) 设备是否已进入 PongoOS（openra1n.exe 跑完、USB 里看到 05ac:4141）？\n"
        "  2) 05ac:4141 是否在 libusbK/WinUSB 驱动下？可用 zadig.exe 给它装 libusbK。"
    )


def upload(h, path):
    data = open(path, "rb").read()
    if len(data) > 128 * 1024 * 1024:
        raise SystemExit("file too large")
    size = ctypes.c_uint32(len(data))
    r = lib.libusb_control_transfer(h, 0x21, 1, 0, 0, ctypes.byref(size), 4, 0)
    if r < 0:
        raise SystemExit("control upload-size failed: %d" % r)
    transferred = ctypes.c_int(0)
    buf = ctypes.create_string_buffer(data)
    r = lib.libusb_bulk_transfer(h, EP_OUT, buf, len(data), ctypes.byref(transferred), 0)
    if r < 0:
        raise SystemExit("bulk upload failed: %d (transferred=%d)" % (r, transferred.value))
    print("uploaded %d bytes" % transferred.value)


def send_cmd(h, cmd):
    c = cmd.encode() + b"\n"
    lib.libusb_control_transfer(h, 0x21, 4, 1, 0, None, 0, 0)
    r = lib.libusb_control_transfer(h, 0x21, 3, 0, 0, c, len(c), 0)
    if r < 0:
        raise SystemExit("command failed: %d" % r)
    print("sent: %s" % cmd)


class Reader(threading.Thread):
    """读 PongoOS 的输出（bulk IN 0x81），直到 stop。"""

    def __init__(self, h):
        super().__init__(daemon=True)
        self.h = h
        self.running = True
        self.buf = ctypes.create_string_buffer(4096)

    def run(self):
        while self.running:
            n = ctypes.c_int(0)
            r = lib.libusb_bulk_transfer(self.h, EP_IN, self.buf, 4096, ctypes.byref(n), 120)
            if r == 0 and n.value > 0:
                try:
                    sys.stdout.write(self.buf.raw[:n.value].decode("utf-8", "replace"))
                except Exception:
                    pass
                sys.stdout.flush()
            elif r not in (0, -7):  # -7 = LIBUSB_ERROR_TIMEOUT
                break

    def stop(self):
        self.running = False


HELP = """命令：
  /send <file>   上传文件到 PongoOS（如 m1n1-boot-xxx.bin）
  /bootm         发 bootm（等价于直接输入 bootm）
  <其它>         原样发送给 pongoOS（如 help、modload、xnu ...）
  /help          本帮助
  /exit          退出
"""


def interactive(h):
    rd = Reader(h)
    rd.start()
    time.sleep(0.5)
    print(HELP)
    try:
        while True:
            try:
                line = input("pongoOS> ").strip()
            except EOFError:
                break
            if not line:
                continue
            if line in ("/exit", "/quit", "exit", "quit"):
                break
            if line == "/help":
                print(HELP)
                continue
            if line.startswith("/send"):
                parts = line.split(None, 1)
                if len(parts) < 2:
                    print("用法: /send <file>")
                    continue
                path = parts[1].strip().strip('"')
                if not os.path.exists(path):
                    print("not found:", path)
                    continue
                upload(h, path)
                time.sleep(2)
                continue
            if line == "/bootm":
                line = "bootm"
            send_cmd(h, line)
            time.sleep(0.3)
    finally:
        rd.stop()
        time.sleep(0.2)


def main():
    args = sys.argv[1:]
    blob = None
    cmd = "bootm"
    if args and args[0] == "--boot":
        args = args[1:]
        if not args:
            raise SystemExit("usage: pongo_term_windows.py --boot <blob> [command]")
        blob = args[0]
        cmd = args[1] if len(args) > 1 else "bootm"
        if not os.path.exists(blob):
            raise SystemExit("not found: " + blob)
    ctx, h = open_pongo()
    try:
        if blob:
            upload(h, blob)
            time.sleep(2)
            send_cmd(h, cmd)
            time.sleep(1.5)
        else:
            interactive(h)
    except KeyboardInterrupt:
        print("\nbye")
    finally:
        try:
            lib.libusb_release_interface(h, 0)
        except Exception:
            pass
        lib.libusb_close(h)
        lib.libusb_exit(ctx)


if __name__ == "__main__":
    main()
