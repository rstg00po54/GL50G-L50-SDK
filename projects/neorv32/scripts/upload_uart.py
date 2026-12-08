#!/usr/bin/env python3
"""Synchronized NEORV32 v1.12.8 UART RAM uploader; no flash writes."""
import argparse
import pathlib
import sys
import time

import serial

def wait_for(port, marker, timeout, abort_on_error=True):
    data = bytearray()
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        chunk = port.read(1)
        if not chunk:
            continue
        data.extend(chunk)
        sys.stdout.buffer.write(chunk)
        sys.stdout.buffer.flush()
        if abort_on_error and b"ERROR_" in data:
            rest = port.read_until(b"\n")
            sys.stdout.buffer.write(rest)
            sys.stdout.buffer.flush()
            raise RuntimeError("Bootloader reported an error; reset before retrying.")
        if marker in data:
            return bytes(data)
    raise RuntimeError("Timeout waiting for " + repr(marker))

def main():
    p = argparse.ArgumentParser()
    p.add_argument("port")
    p.add_argument("image", type=pathlib.Path)
    args = p.parse_args()
    image = args.image.read_bytes()
    if len(image) < 12:
        raise RuntimeError("Invalid executable: too short")
    with serial.Serial(args.port, 19200, timeout=0.1, write_timeout=5,
                       xonxoff=False, rtscts=False, dsrdtr=False) as port:
        port.reset_input_buffer()
        print("Press the FPGA reset button now...", flush=True)
        wait_for(port, b"Press any key to abort.", 30)
        port.write(b" ")
        port.flush()
        wait_for(port, b"CMD:>", 5)
        port.write(b"u")
        port.flush()
        wait_for(port, b"Awaiting", 5)
        wait_for(port, b"... ", 5)
        print("\nSending %d bytes..." % len(image), flush=True)
        for start in range(0, len(image), 32):
            port.write(image[start:start+32])
            port.flush()
            time.sleep(0.02)
        result = wait_for(port, b"CMD:>", max(8, len(image) / 1920 + 5))
        if b"OK" not in result:
            raise RuntimeError("No upload OK acknowledgement")
        print("\nUpload acknowledged; starting application...", flush=True)
        port.write(b"e")
        port.flush()
        end = time.monotonic() + 5
        while time.monotonic() < end:
            data = port.read(1)
            if data:
                sys.stdout.buffer.write(data)
                sys.stdout.buffer.flush()

if __name__ == "__main__":
    try:
        main()
    except (RuntimeError, OSError, serial.SerialException) as exc:
        sys.exit(str(exc))
