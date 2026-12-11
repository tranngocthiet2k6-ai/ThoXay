"""Run on the Ubuntu deployment host: python3 scripts/tests/nginx-map-dns.test.py."""
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile
import time
import unittest
from urllib.error import HTTPError
from urllib.request import urlopen


class MapDnsStartupTest(unittest.TestCase):
    @unittest.skipUnless(shutil.which("nginx"), "requires the deployment host's nginx")
    def test_api_configuration_loads_when_map_dns_is_unavailable(self):
        template = (Path(__file__).resolve().parents[2] / "deploy/aws/nginx.conf.template").read_text()
        with tempfile.TemporaryDirectory(prefix="thoxay-nginx-dns-") as directory:
            root = Path(directory)
            with socket.socket() as listener:
                listener.bind(("127.0.0.1", 0))
                port = listener.getsockname()[1]
            # .invalid must never resolve; tile DNS must not block API startup.
            site = (template.replace("__API_DOMAIN__", "localhost")
                    .replace("tile.openstreetmap.org", "map-dns-unavailable.invalid")
                    .replace("/var/cache/nginx/thoxay-map-tiles", str(root / "cache"))
                    .replace("listen 80;", f"listen 127.0.0.1:{port};"))
            config = root / "nginx.conf"
            config.write_text(
                f"pid {root / 'nginx.pid'};\nerror_log stderr;\nevents {{}}\nhttp {{\n"
                f"access_log off;\nclient_body_temp_path {root / 'client'};\n"
                f"proxy_temp_path {root / 'proxy'};\n{site}\n}}\n")
            result = subprocess.run(
                ["nginx", "-t", "-p", f"{root}/", "-c", str(config)],
                capture_output=True, text=True, timeout=15)
            self.assertEqual(result.returncode, 0, result.stderr)
            process = subprocess.Popen(
                ["nginx", "-p", f"{root}/", "-c", str(config),
                 "-g", "daemon off; master_process off;"],
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            try:
                for attempt in range(30):
                    try:
                        with socket.create_connection(("127.0.0.1", port), timeout=0.1):
                            break
                    except OSError:
                        if process.poll() is not None or attempt == 29:
                            self.fail("Isolated nginx did not start")
                        time.sleep(0.1)
                # A missing tile host is an upstream failure, not an invalid proxy URL.
                with self.assertRaises(HTTPError) as failure:
                    urlopen(f"http://127.0.0.1:{port}/map-tiles/0/0/0.png", timeout=8)
                self.assertEqual(failure.exception.code, 502)
            finally:
                process.terminate()
                process.wait(timeout=5)


if __name__ == "__main__":
    unittest.main()
