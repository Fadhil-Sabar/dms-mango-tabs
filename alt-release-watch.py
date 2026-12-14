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


def keyboard_paths():
	paths = []
	try:
		with open("/proc/bus/input/devices") as f:
			blocks = f.read().split("\n\n")
	except OSError:
		return [p for p in glob.glob("/dev/input/event*")]
	for block in blocks:
		handlers = []
		key_words = []
		for line in block.splitlines():
			if line.startswith("H: Handlers="):
				handlers = line.split("=", 1)[1].split()
			elif line.startswith("B: KEY="):
				key_words = line.split("=", 1)[1].split()
		if not key_words:
			continue
		words = [int(w, 16) for w in reversed(key_words)]
		bits = struct.calcsize("l") * 8
		if not any(k // bits < len(words) and words[k // bits] & (1 << (k % bits)) for k in ALT_KEYS):
			continue
		paths += ["/dev/input/" + h for h in handlers if h.startswith("event")]
	return paths


def open_keyboards():
	fds = []
	for path in keyboard_paths():
		try:
			fds.append(os.open(path, os.O_RDONLY | os.O_NONBLOCK))
		except OSError:
			continue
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
