"""Download a small test asset with retries (used by the recipe tests)."""
import sys
import time
import urllib.request

url, dest = sys.argv[1], sys.argv[2]
for attempt in range(5):
    try:
        urllib.request.urlretrieve(url, dest)
        print(f"downloaded {url} -> {dest}")
        break
    except Exception as e:  # noqa: BLE001
        print(f"attempt {attempt + 1} failed: {e}")
        time.sleep(10 * (attempt + 1))
else:
    sys.exit(1)
