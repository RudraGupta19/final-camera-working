import sys, time, ctypes, re
try:
    import serial
    from serial.tools import list_ports
except Exception:
    serial = None
def key(vk, down):
    flags = 0 if down else 2
    ctypes.windll.user32.keybd_event(vk, 0, flags, 0)
VK_SHIFT = 0x10
VK_F6 = 0x75
VK_F7 = 0x76
VK_F8 = 0x77
VK_F9 = 0x78
def combo(vks):
    if VK_SHIFT in vks:
        key(VK_SHIFT, True)
        time.sleep(0.03)
        for vk in vks:
            if vk != VK_SHIFT:
                key(vk, True)
        for vk in reversed(vks):
            if vk != VK_SHIFT:
                key(vk, False)
        time.sleep(0.03)
        key(VK_SHIFT, False)
    else:
        for vk in vks: key(vk, True)
        for vk in reversed(vks): key(vk, False)
def handle(msg):
    s = msg.upper()
    s = re.sub(r'[^A-Z0-9_]', '', s)
    if not s: 
        try: print("skip: empty")
        except Exception: pass
        return
    m = re.search(r'BTN?([1-4])_?(SHORT|LONG)', s)
    if not m:
        m = re.search(r'([1-4]).*(SHORT|LONG)', s)
    if not m: 
        try: print(f"skip: raw='{msg.strip()}' sanitized='{s}'")
        except Exception: pass
        return
    idx = int(m.group(1))
    kind = m.group(2)
    try: print(f"evt: BTN{idx}_{kind}")
    except Exception: pass
    if idx == 1 and kind == "SHORT": combo([VK_F6])
    elif idx == 1 and kind == "LONG": combo([VK_SHIFT, VK_F6])
    elif idx == 2 and kind == "SHORT": combo([VK_F7])
    elif idx == 2 and kind == "LONG": combo([VK_SHIFT, VK_F7])
    elif idx == 3 and kind == "SHORT": combo([VK_F8])
    elif idx == 3 and kind == "LONG": combo([VK_SHIFT, VK_F8])
    elif idx == 4 and kind == "SHORT": combo([VK_F9])
    elif idx == 4 and kind == "LONG": combo([VK_SHIFT, VK_F9])
def auto_port():
    if serial is None: return None
    ports = list(list_ports.comports())
    for p in ports:
        name = p.device or ""
        if "COM" in name: return name
    return None
def main():
    if sys.platform != "win32":
        sys.exit(1)
    port = None
    if len(sys.argv) >= 2:
        port = sys.argv[1]
    else:
        port = auto_port()
    if serial is None or port is None:
        sys.exit(1)
    ser = None
    while True:
        try:
            if ser is None or not ser.is_open:
                ser = serial.Serial(port=port, baudrate=115200, timeout=0.1)
                try: ser.reset_input_buffer()
                except Exception: pass
            line = ser.readline()
            if line:
                try:
                    s = line.decode("utf-8", errors="ignore")
                except Exception:
                    s = ""
                if s:
                    handle(s)
            else:
                time.sleep(0.01)
        except Exception:
            try: print("port error; retry...")
            except Exception: pass
            try:
                if ser:
                    ser.close()
            except Exception:
                pass
            time.sleep(0.5)
if __name__ == "__main__":
    main()
