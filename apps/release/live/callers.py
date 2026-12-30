# Calls the shop all the time from 8 threads until `stop` exists, and says what came back.
import collections, os, socket, threading
seen = collections.Counter(); lock = threading.Lock()
def call():
    while not os.path.exists("stop"):
        try:
            c = socket.create_connection(("127.0.0.1", 8088), 5); c.sendall(b"GET / HTTP/1.1\r\n\r\n"); got = b""
            while (b := c.recv(4096)): got += b
            what = got.split(b"\r\n\r\n", 1)[1].decode().strip() if b"\r\n\r\n" in got else "nothing"
        except Exception as e: what = "failed: " + type(e).__name__
        with lock: seen[what] += 1
ts = [threading.Thread(target=call) for _ in range(8)]
[t.start() for t in ts]; [t.join() for t in ts]
for k, n in sorted(seen.items()): print(n, k)
