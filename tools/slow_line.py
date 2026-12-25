"""A bad internet connection for tests: stands between a host and its guests, delays every packet and loses some.

    python tools/slow_line.py <port to listen on> <port of the host> [one-way delay in ms] [jitter in ms] [loss in percent]

Then join 127.0.0.1:<port to listen on>. Ends by itself after ten minutes, or with Ctrl+C."""
import heapq
import random
import select
import socket
import sys
import time


def main():
    listen, host = int(sys.argv[1]), int(sys.argv[2])
    delay, jitter, loss = (float(sys.argv[i]) if len(sys.argv) > i else 0.0 for i in (3, 4, 5))
    front = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    front.bind(("127.0.0.1", listen))
    front.setblocking(False)
    guests = {}   # address of a guest -> the socket that speaks for this guest to the host
    owner = {}    # that socket -> address of the guest
    queue = []    # (when it may go on, number, socket, bytes, address)
    number = passed = lost = 0
    ends = time.perf_counter() + 600.0
    while time.perf_counter() < ends:
        ready, _, _ = select.select([front, *owner], [], [], 0.001)
        for sock in ready:
            for _ in range(64):
                try:
                    data, sender = sock.recvfrom(65535)
                except (BlockingIOError, ConnectionResetError):
                    break
                if sock is front:
                    if sender not in guests:
                        up = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
                        up.bind(("127.0.0.1", 0))
                        up.setblocking(False)
                        guests[sender], owner[up] = up, sender
                    out, target = guests[sender], ("127.0.0.1", host)
                else:
                    out, target = front, owner[sock]
                if random.random() * 100.0 < loss:
                    lost += 1
                    continue
                number += 1
                passed += 1
                at = time.perf_counter() + max(0.0, delay + random.uniform(-jitter, jitter)) / 1000.0
                heapq.heappush(queue, (at, number, out, data, target))
        now = time.perf_counter()
        while queue and queue[0][0] <= now:
            _, _, out, data, target = heapq.heappop(queue)
            try:
                out.sendto(data, target)
            except OSError:
                pass
    print("passed %d, lost %d" % (passed, lost))


try:
    main()
except KeyboardInterrupt:
    pass
