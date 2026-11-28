import argparse
import json
import os
from pathlib import Path
import subprocess
import sys
import time
from urllib.error import URLError
from urllib.request import urlopen

ROOT = Path(__file__).resolve().parents[1]
API = ROOT / "services" / "api"
PYTHON = API / ".venv" / "Scripts" / "python.exe"
RELEASE = ROOT / "apps" / "eftr" / "build" / "windows" / "x64" / "runner" / "Release"
APPLICATION = RELEASE / "eftr.exe"
LOCAL = ROOT / ".local"


def healthy():
    try:
        with urlopen("http://127.0.0.1:8765/health", timeout=1) as response:
            data = json.load(response)
            return data.get("service") == "eftr" and data.get("status") == "ok"
    except (URLError, TimeoutError, ValueError, OSError):
        return False


def main():
    parser = argparse.ArgumentParser(description="E-FTR yerel örnek ortamı")
    parser.add_argument("--check", action="store_true", help="Çalıştırma dosyalarını kontrol eder.")
    args = parser.parse_args()
    if not PYTHON.is_file() or not APPLICATION.is_file():
        raise RuntimeError("Önce README içindeki API kurulumunu ve Windows derlemesini tamamlayın.")
    if args.check:
        print("API ortamı ve Windows uygulaması hazır.")
        return
    LOCAL.mkdir(exist_ok=True)
    environment = os.environ.copy()
    environment["EFTR_DATA_DIR"] = str(API / "data")
    environment["EFTR_DATABASE_URL"] = f"sqlite:///{API / 'data' / 'eftr.db'}"
    environment["PYTHONIOENCODING"] = "utf-8"
    server = None
    try:
        if not healthy():
            if not (API / "data" / "eftr.db").exists():
                subprocess.run([str(PYTHON), "-m", "eftr.cli", "seed-demo", "--output", str(LOCAL / "demo-accounts.json")], cwd=API, env=environment, check=True)
            with (LOCAL / "api-out.log").open("ab") as output, (LOCAL / "api-error.log").open("ab") as error:
                server = subprocess.Popen([str(PYTHON), "-m", "uvicorn", "eftr.app:create_app", "--factory", "--host", "127.0.0.1", "--port", "8765", "--no-access-log"], cwd=API, env=environment, stdout=output, stderr=error, creationflags=subprocess.CREATE_NO_WINDOW)
            for _ in range(40):
                if server.poll() is not None:
                    raise RuntimeError("Yerel servis açılamadı. .local/api-error.log dosyasını inceleyin.")
                if healthy():
                    break
                time.sleep(.25)
            else:
                raise RuntimeError("Yerel servis yanıt vermedi.")
        print("E-FTR örnek ortamı açılıyor. Gerçek hasta verisi girmeyin.")
        print(f"Örnek giriş bilgileri: {LOCAL / 'demo-accounts.json'}")
        subprocess.run([str(APPLICATION)], cwd=RELEASE, check=True)
    finally:
        if server is not None and server.poll() is None:
            server.terminate()
            try:
                server.wait(timeout=5)
            except subprocess.TimeoutExpired:
                server.kill()


if __name__ == "__main__":
    try:
        main()
    except (RuntimeError, subprocess.CalledProcessError, OSError) as error:
        print(str(error), file=sys.stderr)
        sys.exit(1)
