#!/usr/bin/env python3
import fcntl
import glob
import os
import select
import struct
import sys
import time

ALT_KEYS = (56, 100)
KEY_BYTES = 96
EV_KEY = 1
EVENT = struct.Struct("llHHi")


def ioc_read(nr, size):
	return (2 << 30) | (size << 16) | (ord("E") << 8) | nr


def has_bit(buf, bit):
	return bool(buf[bit // 8] & (1 << (bit % 8)))


def alt_held(fds):
	for fd in fds:
		buf = bytearray(KEY_BYTES)
		try:
			fcntl.ioctl(fd, ioc_read(0x18, KEY_BYTES), buf)
		except OSError:
			continue
		if any(has_bit(buf, k) for k in ALT_KEYS):
			return True
	return False


def open_keyboards():
	fds = []
	for path in glob.glob("/dev/input/event*"):
		try:
			fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
		except OSError:
			continue
		caps = bytearray(KEY_BYTES)
		try:
			fcntl.ioctl(fd, ioc_read(0x20 + EV_KEY, KEY_BYTES), caps)
		except OSError:
			os.close(fd)
			continue
		if any(has_bit(caps, k) for k in ALT_KEYS):
			fds.append(fd)
		else:
			os.close(fd)
	return fds


def main():
	fds = open_keyboards()
	if not fds:
		print("unavailable", flush=True)
		return 1
	deadline = time.monotonic() + 60
	while alt_held(fds):
		remaining = deadline - time.monotonic()
		if remaining <= 0:
			print("timeout", flush=True)
			return 0
		ready, _, _ = select.select(fds, [], [], min(remaining, 1.0))
		for fd in ready:
			try:
				while os.read(fd, EVENT.size * 64):
					pass
			except BlockingIOError:
				pass
			except OSError:
				pass
	print("released", flush=True)
	return 0


if __name__ == "__main__":
	sys.exit(main())
