"""End-to-end test: render a Flet app in headless Firefox and click a button.

Checks the whole chain: the compiled client starts, connects to the Python
server over the WebSocket, draws the page, and sends the click back.
CanvasKit and the fonts come from the package (no_cdn), not from a CDN.
"""

import os
import shutil
import socket
import threading
import time

import uvicorn
from selenium import webdriver
from selenium.webdriver.common.action_chains import ActionChains

import flet as ft

connected = threading.Event()
clicked = threading.Event()


def main(page: ft.Page):
    page.add(
        ft.Button("click me", expand=True, width=10000, on_click=lambda e: clicked.set())
    )
    connected.set()


app = ft.run(
    main, export_asgi_app=True, no_cdn=True, web_renderer=ft.WebRenderer.CANVAS_KIT
)
with socket.socket() as s:
    s.bind(("127.0.0.1", 0))
    port = s.getsockname()[1]
server = uvicorn.Server(uvicorn.Config(app, host="127.0.0.1", port=port))
threading.Thread(target=server.run, daemon=True).start()
while not server.started:
    time.sleep(0.1)

options = webdriver.FirefoxOptions()
options.add_argument("-headless")
options.binary_location = shutil.which("firefox")
# Anything that is not the local server fails, so a CDN fallback is noticed
options.set_preference("network.proxy.type", 1)
options.set_preference("network.proxy.http", "127.0.0.1")
options.set_preference("network.proxy.http_port", 9)
options.set_preference("network.proxy.ssl", "127.0.0.1")
options.set_preference("network.proxy.ssl_port", 9)
options.set_preference("network.proxy.no_proxies_on", "127.0.0.1")
service = webdriver.FirefoxService(
    executable_path=shutil.which("geckodriver"), log_output=os.devnull
)
driver = webdriver.Firefox(options=options, service=service)
try:
    driver.set_window_size(900, 700)
    driver.get(f"http://127.0.0.1:{port}/")
    assert connected.wait(120), "the client never connected to the Python app"
    print("OK: client connected")
    deadline = time.time() + 60
    while not clicked.is_set() and time.time() < deadline:
        time.sleep(2)
        body = driver.find_element("tag name", "body")
        ActionChains(driver).move_to_element(body).click().perform()
    if os.environ.get("FLET_TEST_SCREENSHOT"):
        driver.save_screenshot(os.environ["FLET_TEST_SCREENSHOT"])
    assert clicked.wait(5), "the click never reached the Python app"
    print("OK: click received by Python")
finally:
    driver.quit()
    server.should_exit = True
