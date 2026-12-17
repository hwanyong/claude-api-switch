"""Waits until every given TCP port on 127.0.0.1 accepts a connection (the mocks the probe scripts start).

usage: python3 -I tests/wait_port.py <port>...
Exit code 0 when every port accepted a connection. Exit code 1, with a stderr line naming each port that
did not, when WAIT_LIMIT_S seconds passed first. The probe scripts start their mocks in the background
and call this in place of a fixed `sleep`; `tests/probe_settings_reload.py` runs it the same way.
"""
import socket, sys, time

# Upper bound for one mock to start listening. tests/mock_cred_origin.py started in 145-226 ms in 60 runs
# (card k44, `python3 -I` start to first accepted connection), so 10 s is about 44 times the slowest run:
# a start that takes longer is a failure to report, not a delay to wait out.
WAIT_LIMIT_S = 10
POLL_S = 0.02


def accepts(port):
    try:
        socket.create_connection(("127.0.0.1", port), 0.2).close()
    except OSError:
        return False
    return True


def main(ports):
    deadline = time.monotonic() + WAIT_LIMIT_S
    waiting = list(ports)
    while waiting and time.monotonic() < deadline:
        waiting = [port for port in waiting if not accepts(port)]
        if waiting:
            time.sleep(POLL_S)
    for port in waiting:
        print(f"wait_port: nothing accepted a connection on 127.0.0.1:{port} within {WAIT_LIMIT_S} s", file=sys.stderr)
    return 1 if waiting else 0


if __name__ == "__main__":
    if len(sys.argv) < 2 or not all(arg.isdigit() for arg in sys.argv[1:]):
        sys.exit("usage: python3 -I tests/wait_port.py <port>...")
    sys.exit(main([int(arg) for arg in sys.argv[1:]]))
